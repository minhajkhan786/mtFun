// File: lib/Passbook/BidHistoryPage.dart
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../ulits/Constents.dart';

class BidHistoryPage extends StatefulWidget {
  const BidHistoryPage({Key? key}) : super(key: key);
  @override
  State<BidHistoryPage> createState() => _BidHistoryPageState();
}

class _BidHistoryPageState extends State<BidHistoryPage> {
  // THEME COLORS
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _brand = Color(0xFFE74C3C); // primary accent (red)
  static const Color _accent = Color(0xFFFF9800); // orange accent
  static const Color _softGrey = Color(0xFF8B8F97);

  List<BetHistoryEntry> entries = [];
  bool loading = false;

  // Default to today's data
  DateTime _selectedFromDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    fetchEntries();
  }

  Future<void> fetchEntries() async {
    setState(() => loading = true);

    final storage = GetStorage();
    final token = (storage.read("accessToken") ?? '').toString();
    final registerId = (storage.read("registerId") ?? '').toString();

    final url = Uri.parse('${Constant.apiEndpoint}bet-history');

    // Format yyyy-MM-dd
    final String formattedFromDate = DateFormat(
      'yyyy-MM-dd',
    ).format(_selectedFromDate);

    final body = {
      'registerId': registerId,
      'pageIndex': 1,
      'recordLimit': 10000,
      'placeType': 'game',
      'fromDate': formattedFromDate,
    };

    log("Fetching Bid History entries...");
    log("Register Id: $registerId");
    log("Access Token: ${token.isNotEmpty ? '*' : '(empty)'}");
    log("Request Body: ${jsonEncode(body)}");

    try {
      final res = await http.post(
        url,
        headers: <String, String>{
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      log("Response Status Code: ${res.statusCode}");
      log("Response Body: ${res.body}");

      if (res.statusCode == 200) {
        Map<String, dynamic> data;
        try {
          data = jsonDecode(res.body) as Map<String, dynamic>;
        } catch (_) {
          debugPrint('Invalid JSON in response');
          setState(() => entries = []);
          return;
        }

        // Handle 'info' possibly being "" (empty string) from server
        final info =
            (data['info'] is String && (data['info'] as String).isEmpty)
            ? null
            : data['info'] as Map<String, dynamic>?;

        if (info != null) {
          final list = (info['list'] as List?) ?? [];
          setState(() {
            entries = list
                .map((e) => BetHistoryEntry.fromJson(e as Map<String, dynamic>))
                .toList();
          });
          log("Parsed Bid History entries count: ${entries.length}");
        } else {
          setState(() => entries = []);
          debugPrint('Info field is null or empty in API response');
        }
      } else {
        debugPrint('Error ${res.statusCode}: ${res.body}');
        setState(() => entries = []);
      }
    } catch (e) {
      debugPrint('Exception: $e');
      setState(() => entries = []);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedFromDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (BuildContext context, Widget? child) {
        if (child == null) return const SizedBox.shrink();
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
          child: child,
        );
      },
    );
    if (picked != null && picked != _selectedFromDate) {
      setState(() => _selectedFromDate = picked);
      await fetchEntries(); // refresh for new date
    }
  }

  @override
  void dispose() {
    // Lock orientation to portrait as before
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
        title: Text(
          "Bid History",
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: false,
        actions: [
          // date chip + calendar
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFECECEC)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.event, size: 16, color: _brand),
                      const SizedBox(width: 6),
                      Text(
                        dateLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: "Pick date",
                  icon: const Icon(Icons.calendar_month, color: _brand),
                  onPressed: () => _selectDate(context),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: loading
                  ? const Center(
                      child: CircularProgressIndicator(color: _brand),
                    )
                  : entries.isEmpty
                  ? const Center(
                      child: Text(
                        "No bid entries found.",
                        style: TextStyle(color: _softGrey, fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      itemCount: entries.length,
                      itemBuilder: (context, index) =>
                          _buildPlayedMatchCard(entries[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- UI helpers ----------

  Color _statusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('win') ||
        s.contains('good luck') ||
        s.contains('best of luck')) {
      return Colors.green;
    }
    if (s.contains('pending') || s.contains('processing')) return _accent;
    if (s.contains('lost') || s.contains('loss') || s.contains('fail'))
      return _brand;
    return Colors.black87;
  }

  Widget _statusChip(String status) {
    final c = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withOpacity(0.25)),
      ),
      child: Text(
        status,
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12.5),
      ),
    );
  }

  Widget _tagChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFECECEC)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _softGrey),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayedMatchCard(BetHistoryEntry entry) {
    // Amount formatting
    String displayAmount = entry.amount;
    final num? parsedAmount = num.tryParse(entry.amount);
    if (parsedAmount != null) {
      displayAmount = NumberFormat.decimalPattern().format(parsedAmount);
    }

    final Color statusCol = _statusColor(entry.status);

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
          // Header with subtle gradient
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_brand.withOpacity(.10), Colors.white],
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
                // icon circle
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(Icons.sports_esports, color: _brand),
                  ),
                ),
                const SizedBox(width: 12),
                // Title & chips
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 🔹 FULL title (no ellipsis, wraps to as many lines as needed)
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
                          // ❌ Bet Type chip removed as requested
                          _tagChip(
                            Icons.grid_view_rounded,
                            "Digit: ${entry.digit}",
                          ),
                          SizedBox(width: 8),
                          _tagChip(
                            Icons.currency_rupee,
                            "Amount: ${entry.amount}",
                          ),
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

          // Body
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
                          color: statusCol,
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

  Widget _kv(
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
        const SizedBox(height: 4),
        Text(
          v,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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

  // (kept for future reuse)
  Widget _navButton(String label, bool enabled, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          height: 45,
          decoration: BoxDecoration(
            color: enabled ? _brand : Colors.grey,
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Center(
            child: Text(
              "label",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Data model
class BetHistoryEntry {
  final String date; // "bidDate"
  final String gameName; // "title"
  final String betType; // "gameType"
  final String digit; // "selectedDigit"
  final String amount; // "bidAmount"
  final String transactionTime; // "bidTime"
  final String bidId; // "bidId"
  final String winAmount; // "winAmount"
  final String status; // "statusText"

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
