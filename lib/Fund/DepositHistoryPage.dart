import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../ulits/Constents.dart';

class DepositHistoryPage extends StatefulWidget {
  const DepositHistoryPage({Key? key}) : super(key: key);

  @override
  State<DepositHistoryPage> createState() => _DepositHistoryPageState();
}

class _DepositHistoryPageState extends State<DepositHistoryPage> {
  late Future<List<DepositHistoryItem>> _depositFuture;
  final storage = GetStorage();

  String accessToken = '';
  String registerId = '';

  // THEME
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _softGrey = Color(0xFF8B8F97);

  @override
  void initState() {
    super.initState();
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    _depositFuture = fetchDepositHistory();
  }

  Future<List<DepositHistoryItem>> fetchDepositHistory() async {
    final uri = Uri.parse('${Constant.apiEndpoint}deposit-fund-history');

    log('Deposit History URI: $uri');
    log('Access Token: ' + accessToken);

    final requestBody = jsonEncode({
      'registerId': registerId,
      'pageIndex': 1,
      'recordLimit': 1000000,
    });

    log("Deposit History Request Body: $requestBody");

    final response = await http.post(
      uri,
      headers: {
        'deviceId': 'qwert',
        'deviceName': 'sm2233',
        'accessStatus': '1',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $accessToken',
      },
      body: requestBody,
    );

    final data = jsonDecode(response.body);
    log('API Response Status Code: ${response.statusCode}');
    log('API Response Body: ${response.body}');

    if (response.statusCode == 200) {
      if (data['status'] == true && data['info'] != null) {
        final List<dynamic> list = data['info']['list'] ?? [];
        return list.map((e) => DepositHistoryItem.fromJson(e)).toList();
      }
      return [];
    } else {
      throw Exception(
        'Failed to load deposit history: ${response.statusCode} - ${response.body}',
      );
    }
  }

  // ------- helpers for UI -------
  Color _statusColor(String status) {
    final s = status.toLowerCase();
    if (s == 'completed' || s == 'success') return const Color(0xFF2E7D32);
    if (s == 'pending' || s == 'processing') return const Color(0xFFF39C12);
    return const Color(0xFFD32F2F);
  }

  IconData _statusIcon(String status) {
    final s = status.toLowerCase();
    if (s == 'completed' || s == 'success') return Icons.check_circle_rounded;
    if (s == 'pending' || s == 'processing') return Icons.access_time_rounded;
    return Icons.cancel_rounded;
  }

  Widget _statusChip(String status) {
    final c = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withOpacity(.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), size: 16, color: c),
          const SizedBox(width: 6),
          Text(
            status,
            style: TextStyle(
              color: c,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              letterSpacing: .2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvRow(String key, String value, {TextStyle? valueStyle}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            key,
            style: const TextStyle(
              color: _softGrey,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style:
                valueStyle ??
                const TextStyle(
                  color: Colors.black87,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
          'Fund Deposit History',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: _brandRed,
          onRefresh: () async {
            setState(() => _depositFuture = fetchDepositHistory());
            await _depositFuture;
          },
          child: FutureBuilder<List<DepositHistoryItem>>(
            future: _depositFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: _brandRed,
                    ),
                  ),
                );
              }
              if (snapshot.hasError) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFECECEC)),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: _brandRed,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Error: ${snapshot.error}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.black87,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: () => setState(
                              () => _depositFuture = fetchDepositHistory(),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _brandRed,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }

              final list = snapshot.data ?? [];
              if (list.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(24),
                  children: const [
                    SizedBox(height: 40),
                    Icon(Icons.receipt_long, size: 54, color: _softGrey),
                    SizedBox(height: 12),
                    Center(
                      child: Text(
                        'No deposit history found',
                        style: TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                itemCount: list.length,
                itemBuilder: (context, index) => _historyTile(list[index]),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _historyTile(DepositHistoryItem item) {
    final statusColor = _statusColor(item.statusText);
    final amt = double.tryParse(item.amount) ?? 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _brandRed.withOpacity(.08), width: 1),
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
          // top row: date + status chip
          Row(
            children: [
              const Icon(Icons.event, size: 18, color: Colors.black54),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.requestDate,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
              ),
              _statusChip(item.statusText),
            ],
          ),
          const Divider(height: 18),

          _kvRow(
            'Amount',
            '₹ ${amt.toStringAsFixed(2)}',
            valueStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF2E7D32),
            ),
          ),
          const SizedBox(height: 6),
          _kvRow('Narration', item.remark),
          const SizedBox(height: 6),
          if (item.txId.isNotEmpty) _kvRow('Txn ID', item.txId),
        ],
      ),
    );
  }
}

/* ---------------- Model ---------------- */
class DepositHistoryItem {
  final String txId;
  final String requestDate;
  final String amount; // from API as String
  final String remark; // narration
  final String statusText; // status

  DepositHistoryItem({
    required this.txId,
    required this.requestDate,
    required this.amount,
    required this.remark,
    required this.statusText,
  });

  factory DepositHistoryItem.fromJson(Map<String, dynamic> json) {
    return DepositHistoryItem(
      txId: json['txId'] ?? '',
      requestDate: json['requestDate'] ?? 'Unknown Date',
      amount: json['amount']?.toString() ?? '0',
      remark: json['remark'] ?? 'No Details',
      statusText: json['statusText'] ?? 'Unknown',
    );
  }
}
