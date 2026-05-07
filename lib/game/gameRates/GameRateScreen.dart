import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:funmatka/ulits/Constents.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

class GameRateScreen extends StatefulWidget {
  const GameRateScreen({super.key});

  @override
  State<GameRateScreen> createState() => _GameRateScreenState();
}

class _GameRateScreenState extends State<GameRateScreen> {
  // THEME
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _surface = Color(0xFFF7F7FA);
  static const Color _card = Colors.white;
  static const Color _softGrey = Color(0xFF6B7280);
  static const Color _textDark = Color(0xFF111827);

  Map<String, dynamic>? _gameRates;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _fetchGameRates();
  }

  Future<void> _fetchGameRates() async {
    setState(() => _loading = true);

    final storage = GetStorage();
    final token = (storage.read("accessToken") ?? "").toString();

    try {
      final url = Uri.parse('${Constant.apiEndpoint}game-rate');
      final res = await http.get(
        url,
        headers: {
          'deviceId': (storage.read('deviceId') ?? 'flutter_device').toString(),
          'deviceName': (storage.read('deviceName') ?? 'Flutter_App')
              .toString(),
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (res.statusCode == 200) {
        final jsonData = jsonDecode(res.body);
        setState(
          () =>
              _gameRates = (jsonData['info'] as Map?)?.cast<String, dynamic>(),
        );
      } else {
        _showSnack('Failed to load game rates (${res.statusCode})');
      }
    } catch (e) {
      _showSnack('Network error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /* ---------- UI helpers ---------- */

  Widget _appBar() {
    return AppBar(
      backgroundColor: _surface,
      elevation: 0,
      leadingWidth: 52,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: InkWell(
          onTap: () => Navigator.pop(context),
          borderRadius: BorderRadius.circular(24),
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: _brandRed,
              shape: BoxShape.circle,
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
        "Game Rates",
        style: TextStyle(
          color: _textDark,
          fontWeight: FontWeight.w800,
          fontSize: 18,
        ),
      ),
      centerTitle: false,
    );
  }

  Widget _sectionTitle(String title) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [_brandRed.withOpacity(.20), _brandRed.withOpacity(.10)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Icon(Icons.stars_rounded, color: _brandRed),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: _textDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rateTile(String label, String value, IconData icon) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 6),
          ),
        ],
        border: Border.all(color: const Color(0xFFECEFF3)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _brandRed.withOpacity(.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: _brandRed),
        ),
        title: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w800, color: _textDark),
        ),
        subtitle: const Text(
          "Win Ratio",
          style: TextStyle(color: _softGrey, fontSize: 12.5),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _brandRed,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconForKey(String key) {
    switch (key) {
      case 'singleDigit':
        return Icons.looks_one_rounded;
      case 'jodi':
        return Icons.all_inclusive_rounded;
      case 'singlePanna':
        return Icons.grid_view_rounded;
      case 'doublePanna':
        return Icons.grid_on_rounded;
      case 'triplePanna':
        return Icons.apps_rounded;
      case 'halfSangam':
        return Icons.call_split_rounded;
      case 'fullSangam':
        return Icons.merge_type_rounded;
      default:
        return Icons.stacked_bar_chart_rounded;
    }
  }

  String _labelForKey(String key) {
    switch (key) {
      case 'singleDigit':
        return 'Single';
      case 'jodi':
        return 'Jodi';
      case 'singlePanna':
        return 'Single Panna';
      case 'doublePanna':
        return 'Double Panna';
      case 'triplePanna':
        return 'Triple Panna';
      case 'halfSangam':
        return 'Half Sangam';
      case 'fullSangam':
        return 'Full Sangam';
      default:
        return key;
    }
  }

  Widget _ratesSection(String title, Map<String, dynamic>? rates) {
    if (rates == null || rates.isEmpty) return const SizedBox.shrink();

    final items = rates.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(title),
        const SizedBox(height: 8),
        ...items.map((e) {
          final label = _labelForKey(e.key);
          final value = '${e.value}';
          final icon = _iconForKey(e.key);
          return _rateTile(label, value, icon);
        }),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: RefreshIndicator(
          color: _brandRed,
          onRefresh: _fetchGameRates,
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: _brandRed,
                    ),
                  ),
                )
              : (_gameRates == null)
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: const [
                    SizedBox(height: 80),
                    Center(
                      child: Text(
                        "No data available.",
                        style: TextStyle(
                          color: _softGrey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              : SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ratesSection(
                        'Game Win Ratio for All Bids',
                        (_gameRates!['gameRate'] as Map?)
                            ?.cast<String, dynamic>(),
                      ),
                      _ratesSection(
                        'King Starline Game Win Ratio',
                        (_gameRates!['starlineGameRate'] as Map?)
                            ?.cast<String, dynamic>(),
                      ),
                      _ratesSection(
                        'King Jackpot Win Ratio',
                        (_gameRates!['jackpotGameRate'] as Map?)
                            ?.cast<String, dynamic>(),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
