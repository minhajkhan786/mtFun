import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../ulits/Constents.dart';

class KingStarlineBidHistoryScreen extends StatefulWidget {
  const KingStarlineBidHistoryScreen({Key? key}) : super(key: key);
  @override
  State<KingStarlineBidHistoryScreen> createState() =>
      _KingStarlineBidHistoryScreenState();
}

class _KingStarlineBidHistoryScreenState
    extends State<KingStarlineBidHistoryScreen> {
  List<BetHistoryEntry> entries = [];
  bool loading = false;
  DateTime _selectedFromDate = DateTime.now();

  // THEME (aligned with your Jackpot screen)
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _brand = Color(0xFFE74C3C);
  static const Color _softGrey = Color(0xFF8B8F97);

  @override
  void initState() {
    super.initState();
    fetchEntries();
  }

  Future<void> fetchEntries() async {
    setState(() => loading = true);

    final url = '${Constant.apiEndpoint}bet-history';
    final token = GetStorage().read("accessToken") ?? '';
    final registerId = GetStorage().read("registerId") ?? '';

    final fromDate = DateFormat('yyyy-MM-dd').format(_selectedFromDate);

    final body = jsonEncode({
      'registerId': registerId,
      'pageIndex': 1,
      'recordLimit': 10000,
      'placeType': 'starline', // ⭐ same API with starline
      'fromDate': fromDate,
    });

    log("▶ Fetching Starline for $fromDate");
    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final info =
            (data['info'] is String && (data['info'] as String).isEmpty)
            ? null
            : data['info'] as Map<String, dynamic>?;

        if (info != null) {
          final list = (info['list'] as List<dynamic>? ?? [])
              .map((e) => BetHistoryEntry.fromJson(e))
              .toList();
          setState(() => entries = list);
        } else {
          setState(() => entries = []);
        }
      } else {
        log('HTTP ${res.statusCode}: ${res.body}');
        setState(() => entries = []);
      }
    } catch (e) {
      log('Exception: $e');
      setState(() => entries = []);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedFromDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: _brand,
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: _brand),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedFromDate) {
      setState(() => _selectedFromDate = picked);
      await fetchEntries();
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('dd-MM-yyyy').format(_selectedFromDate);

    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: 64,
        leadingWidth: 50,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: _brand,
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
        titleSpacing: 5,
        title: const Text(
          'Fun Starline Bid History', // same style as Jackpot
          style: TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: false,
        actions: [
          _DatePill(
            text: dateLabel,
            brand: _brand,
            onTap: () => _selectDate(context),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              onPressed: () => _selectDate(context),
              tooltip: 'Pick date',
              icon: const Icon(
                Icons.calendar_month,
                size: 22,
                color: _brand, // only icon (no red background)
              ),
              splashRadius: 22,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator(color: _brand))
            : entries.isEmpty
            ? const Center(
                child: Text(
                  "No bid entries found.",
                  style: TextStyle(
                    color: _softGrey,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                itemCount: entries.length,
                itemBuilder: (_, i) => _buildPlayedMatchCard(entries[i]),
              ),
      ),
    );
  }

  /* ---------- Card UI (same as your Jackpot screen) ---------- */

  Widget _buildPlayedMatchCard(BetHistoryEntry entry) {
    // Pretty amount
    String amountText = entry.amount;
    final num? amt = num.tryParse(entry.amount);
    if (amt != null) {
      amountText = NumberFormat.decimalPattern().format(amt);
    }

    final Color statusColor = _statusColor(entry.status);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFECECEC), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // header tint + FULL title
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_brand.withOpacity(.08), Colors.white],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CircleIcon(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // FULL game title (no ellipsis)
                      Text(
                        entry.gameName,
                        softWrap: true,
                        maxLines: null,
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _tagChip(
                            Icons.grid_view_rounded,
                            "Digit: ${entry.digit}",
                          ),
                          SizedBox(width: 8),
                          _tagChip(Icons.currency_rupee, "Amount: $amountText"),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _statusChip(entry.status),
              ],
            ),
          ),

          // body
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _kv("Bid Date", entry.date)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _kv(
                        "Txn Time",
                        entry.transactionTime,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _kv("Bid ID", entry.bidId)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _kv(
                        "Win Amount",
                        entry.winAmount,
                        alignEnd: true,
                        valueStyle: TextStyle(
                          color: (num.tryParse(entry.winAmount) ?? 0) > 0
                              ? Colors.green
                              : Colors.black87,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Divider(color: Colors.grey.shade200, height: 24),
                Row(
                  children: [
                    const Icon(Icons.info_outline, size: 18, color: _softGrey),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.status,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /* ---------- helpers ---------- */

  static Color _statusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('win') || s.contains('good') || s.contains('best')) {
      return Colors.green;
    }
    if (s.contains('pending') || s.contains('process')) return Colors.orange;
    if (s.contains('lose') || s.contains('reject') || s.contains('fail')) {
      return Colors.red;
    }
    return Colors.black87;
  }

  static Widget _statusChip(String status) {
    final c = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(.1),
        border: Border.all(color: c.withOpacity(.22)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: c,
          fontWeight: FontWeight.w800,
          fontSize: 12.5,
          letterSpacing: .2,
        ),
      ),
    );
  }

  static Widget _tagChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FA),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE8EAF0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.black54),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  static Widget _kv(
    String k,
    String v, {
    bool alignEnd = false,
    TextStyle? valueStyle,
  }) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          k,
          style: const TextStyle(
            color: _softGrey,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          v,
          softWrap: true,
          maxLines: null,
          style:
              valueStyle ??
              const TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
        ),
      ],
    );
  }
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon();
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: const Center(child: Icon(Icons.sports_esports, color: Colors.red)),
    );
  }
}

/* ---------- Date pill shown in the AppBar (same as Jackpot) ---------- */
class _DatePill extends StatelessWidget {
  final String text;
  final Color brand;
  final VoidCallback onTap;

  const _DatePill({
    required this.text,
    required this.brand,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFECECEC)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: Color(0xFFFDECEA),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.event, size: 14, color: brand),
            ),
            const SizedBox(width: 8),
            Text(
              text,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------- DATA MODEL ---------- */

class BetHistoryEntry {
  final String date; // bidDate
  final String gameName; // title
  final String betType; // gameType
  final String digit; // selectedDigit
  final String amount; // bidAmount
  final String transactionTime; // bidTime
  final String bidId; // bidId
  final String winAmount; // winAmount
  final String status; // statusText

  BetHistoryEntry({
    required this.date,
    required this.gameName,
    required this.betType,
    required this.digit,
    required this.amount,
    required this.transactionTime,
    required this.bidId,
    required this.winAmount,
    required this.status,
  });

  factory BetHistoryEntry.fromJson(Map<String, dynamic> json) {
    return BetHistoryEntry(
      date: (json['bidDate'] ?? 'Unknown Date').toString(),
      gameName: (json['title'] ?? 'Unknown Game').toString(),
      betType: (json['gameType'] ?? 'N/A').toString(),
      digit: (json['selectedDigit'] ?? 'N/A').toString(),
      amount: (json['bidAmount'] ?? '0').toString(),
      transactionTime: (json['bidTime'] ?? 'Unknown Time').toString(),
      bidId: (json['bidId'] ?? 'N/A').toString(),
      winAmount: (json['winAmount'] ?? '0').toString(),
      status: (json['statusText'] ?? 'Pending').toString(),
    );
  }
}
