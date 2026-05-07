import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../ulits/Constents.dart';

class WithdrawalHistoryPage extends StatefulWidget {
  const WithdrawalHistoryPage({super.key});

  @override
  State<WithdrawalHistoryPage> createState() => _WithdrawalHistoryPageState();
}

class _WithdrawalHistoryPageState extends State<WithdrawalHistoryPage> {
  late Future<List<WithdrawalItem>> _withdrawFuture;
  final String apiUrl = '${Constant.apiEndpoint}withdrawal-fund-history';
  final GetStorage storage = GetStorage();
  String accessToken = '';
  String registerId = '';

  // toggle this true while debugging API
  static const bool _kDebugApi = false;

  // THEME
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _softGrey = Color(0xFF8B8F97);

  @override
  void initState() {
    super.initState();
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    _withdrawFuture = fetchWithdrawals();

    storage.listenKey('accessToken', (value) {
      setState(() {
        accessToken = value ?? '';
        _withdrawFuture = fetchWithdrawals();
      });
    });
    storage.listenKey('registerId', (value) {
      setState(() {
        registerId = value ?? '';
        _withdrawFuture = fetchWithdrawals();
      });
    });
  }

  Future<List<WithdrawalItem>> fetchWithdrawals() async {
    if (accessToken.isEmpty || registerId.isEmpty) return [];

    final url = Uri.parse(apiUrl);

    // try to send registerId as number if possible
    final int? ridNum = int.tryParse(registerId);
    final payload = {
      'registerId': ridNum ?? registerId,
      'pageIndex': 1,
      'recordLimit': 100000, // itna kaafi hai
    };

    final response = await http
        .post(
          url,
          headers: {
            'deviceId': 'qwert',
            'deviceName': 'sm2233',
            'accessStatus': '1',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $accessToken',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 25));

    if (_kDebugApi) {
      debugPrint('API ${response.request?.url}');
      debugPrint('Status: ${response.statusCode}');
      debugPrint('Body: ${response.body}');
    }

    if (response.statusCode != 200) {
      throw Exception(
        'HTTP ${response.statusCode}: ${response.reasonPhrase ?? ''}',
      );
    }

    // ensure JSON
    late final Map<String, dynamic> root;
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        root = decoded;
      } else {
        // sometimes APIs return list directly
        if (decoded is List) {
          return decoded
              .map<WithdrawalItem>((e) => WithdrawalItem.fromJson(_asMap(e)))
              .toList();
        }
        throw const FormatException('Top-level JSON is not an object/array');
      }
    } catch (e) {
      final preview = response.body.length > 240
          ? response.body.substring(0, 240) + '…'
          : response.body;
      throw Exception('Non-JSON response. Preview: $preview');
    }

    // extract list from several common shapes
    final List<dynamic> itemsDynamic = _extractList(root);

    // if still empty but API indicates no records, just return []
    if (itemsDynamic.isEmpty) {
      return [];
    }

    return itemsDynamic
        .map<WithdrawalItem>((e) => WithdrawalItem.fromJson(_asMap(e)))
        .toList();
  }

  // ---- helpers to safely read list from many shapes ----
  List<dynamic> _extractList(Map<String, dynamic> m) {
    // info.list / info.records
    if (m['info'] is Map) {
      final info = m['info'] as Map;
      if (info['list'] is List) return List<dynamic>.from(info['list']);
      if (info['records'] is List) return List<dynamic>.from(info['records']);
      if (info['data'] is List) return List<dynamic>.from(info['data']);
    }
    // data.list / data.records / data
    if (m['data'] is Map) {
      final data = m['data'] as Map;
      if (data['list'] is List) return List<dynamic>.from(data['list']);
      if (data['records'] is List) return List<dynamic>.from(data['records']);
      if (data['items'] is List) return List<dynamic>.from(data['items']);
    }
    if (m['data'] is List) return List<dynamic>.from(m['data']);
    if (m['list'] is List) return List<dynamic>.from(m['list']);
    if (m['records'] is List) return List<dynamic>.from(m['records']);
    if (m['items'] is List) return List<dynamic>.from(m['items']);
    if (m['info'] is List) return List<dynamic>.from(m['info']);
    // some APIs do { result: [...] }
    if (m['result'] is List) return List<dynamic>.from(m['result']);
    return const [];
  }

  Map<String, dynamic> _asMap(dynamic e) {
    if (e is Map<String, dynamic>) return e;
    if (e is Map) return Map<String, dynamic>.from(e);
    throw const FormatException('List item is not an object');
  }

  // ------- helpers for UI -------
  Color _statusColor(String status) {
    final s = status.toLowerCase();
    if (s == 'completed' || s == 'success' || s == 'approved')
      return const Color(0xFF2E7D32);
    if (s == 'pending' || s == 'processing') return const Color(0xFFF39C12);
    return const Color(0xFFD32F2F);
  }

  IconData _statusIcon(String status) {
    final s = status.toLowerCase();
    if (s == 'completed' || s == 'success' || s == 'approved')
      return Icons.check_circle_rounded;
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
          'Fund Withdraw History',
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
            setState(() => _withdrawFuture = fetchWithdrawals());
            await _withdrawFuture;
          },
          child: FutureBuilder<List<WithdrawalItem>>(
            future: _withdrawFuture,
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
                              () => _withdrawFuture = fetchWithdrawals(),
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
                        'No withdraw history found.',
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
                itemBuilder: (_, i) => _historyTile(list[i]),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _historyTile(WithdrawalItem item) {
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
            '₹ ${item.amount.toStringAsFixed(2)}',
            valueStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF2E7D32),
            ),
          ),
          const SizedBox(height: 6),

          _kvRow('Withdraw Mode', item.withdrawMode),

          if (item.upiId.isNotEmpty) ...[
            const SizedBox(height: 6),
            _kvRow('UPI ID', item.upiId),
          ],

          if (item.bankName.isNotEmpty ||
              item.accountHolderName.isNotEmpty ||
              item.accountNumber.isNotEmpty ||
              item.ifscCode.isNotEmpty) ...[
            const SizedBox(height: 6),
            _kvRow('Bank Name', item.bankName),
            const SizedBox(height: 4),
            _kvRow('A/C Holder', item.accountHolderName),
            const SizedBox(height: 4),
            _kvRow('A/C No.', item.accountNumber),
            const SizedBox(height: 4),
            _kvRow('IFSC Code', item.ifscCode),
          ],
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
}

/* --------- Model --------- */
class WithdrawalItem {
  final String requestDate;
  final double amount;
  final String fundId;
  final String withdrawMode;
  final String upiId;
  final String bankName;
  final String accountHolderName;
  final String accountNumber;
  final String ifscCode;
  final String requestType;
  final String statusText;

  WithdrawalItem({
    required this.requestDate,
    required this.amount,
    required this.fundId,
    required this.withdrawMode,
    required this.upiId,
    required this.bankName,
    required this.accountHolderName,
    required this.accountNumber,
    required this.ifscCode,
    required this.requestType,
    required this.statusText,
  });

  factory WithdrawalItem.fromJson(Map<String, dynamic> j) {
    // possible nested bank object
    final Map<String, dynamic> bank = (j['bank'] is Map)
        ? Map<String, dynamic>.from(j['bank'])
        : {};

    String _s(dynamic v) => (v ?? '').toString();
    double _d(dynamic v) =>
        double.tryParse(_s(v).trim().isEmpty ? '0' : _s(v)) ?? 0.0;

    // normalize status
    String status = _s(
      j['statusText'].toString().isNotEmpty ? j['statusText'] : j['status'],
    );
    if (status.isEmpty && j['state'] != null) status = _s(j['state']);
    if (status.isEmpty && j['isApproved'] is bool)
      status = (j['isApproved'] ? 'Approved' : 'Pending');

    // normalize date keys
    final String date = _s(
      j['requestDate'].toString().isNotEmpty
          ? j['requestDate']
          : (j['createdAt'] ?? j['created_at'] ?? j['date'] ?? 'N/A'),
    );

    // normalize amount keys
    final double amt = _d(
      j['amount'] ?? j['withdrawAmount'] ?? j['amt'] ?? j['value'],
    );

    return WithdrawalItem(
      requestDate: date,
      amount: amt,
      fundId: _s(j['fundId'] ?? j['id'] ?? j['_id']),
      withdrawMode: _s(
        j['withdrawMode'] ??
            j['mode'] ??
            j['paymentMode'] ??
            j['payment_mode'] ??
            'N/A',
      ),
      upiId: _s(j['upiId'] ?? j['upi'] ?? j['vpa']),
      bankName: _s(j['bankName'] ?? bank['name'] ?? bank['bankName']),
      accountHolderName: _s(
        j['accountHolderName'] ??
            bank['accountHolder'] ??
            bank['accountHolderName'],
      ),
      accountNumber: _s(
        j['accountNumber'] ?? bank['accountNumber'] ?? bank['accNo'],
      ),
      ifscCode: _s(j['ifscCode'] ?? bank['ifsc'] ?? bank['ifscCode']),
      requestType: _s(j['requestType'] ?? j['type'] ?? 'N/A'),
      statusText: status.isEmpty ? 'Unknown' : status,
    );
  }
}

// import 'dart:convert';
//
// import 'package:flutter/material.dart';
// import 'package:get_storage/get_storage.dart';
// import 'package:http/http.dart' as http;
//
// import '../ulits/Constents.dart';
//
// class WithdrawalHistoryPage extends StatefulWidget {
//   const WithdrawalHistoryPage({super.key});
//
//   @override
//   State<WithdrawalHistoryPage> createState() => _WithdrawalHistoryPageState();
// }
//
// class _WithdrawalHistoryPageState extends State<WithdrawalHistoryPage> {
//   late Future<List<WithdrawalItem>> _withdrawFuture;
//   final String apiUrl = '${Constant.apiEndpoint}withdrawal-fund-history';
//   final GetStorage storage = GetStorage();
//   String accessToken = '';
//   String registerId = '';
//
//   // THEME
//   static const Color _surface = Color(0xFFF9F9FB);
//   static const Color _brandRed = Color(0xFFE74C3C);
//   static const Color _softGrey = Color(0xFF8B8F97);
//
//   @override
//   void initState() {
//     super.initState();
//     accessToken = storage.read('accessToken') ?? '';
//     registerId = storage.read('registerId') ?? '';
//     _withdrawFuture = fetchWithdrawals();
//
//     storage.listenKey('accessToken', (value) {
//       setState(() {
//         accessToken = value ?? '';
//         _withdrawFuture = fetchWithdrawals();
//       });
//     });
//     storage.listenKey('registerId', (value) {
//       setState(() {
//         registerId = value ?? '';
//         _withdrawFuture = fetchWithdrawals();
//       });
//     });
//   }
//
//   Future<List<WithdrawalItem>> fetchWithdrawals() async {
//     if (accessToken.isEmpty || registerId.isEmpty) {
//       return [];
//     }
//
//     final url = Uri.parse('${Constant.apiEndpoint}withdrawal-fund-history');
//     final headers = {
//       'deviceId': 'qwert',
//       'deviceName': 'sm2233',
//       'accessStatus': '1',
//       'Content-Type': 'application/json',
//       'Authorization': 'Bearer $accessToken',
//     };
//     final body = jsonEncode({
//       'registerId': registerId,
//       'pageIndex': 1,
//       'recordLimit': 10000000,
//     });
//
//     final response = await http.post(url, headers: headers, body: body);
//     if (response.statusCode == 200) {
//       final Map<String, dynamic> responseData = json.decode(response.body);
//       if (responseData.containsKey('info') &&
//           responseData['info'] is Map &&
//           responseData['info'].containsKey('list') &&
//           responseData['info']['list'] is List) {
//         final List<dynamic> withdrawalListJson = responseData['info']['list'];
//         return withdrawalListJson
//             .map((json) => WithdrawalItem.fromJson(json))
//             .toList();
//       }
//       throw Exception('Unexpected API response structure');
//     } else {
//       throw Exception('Failed (${response.statusCode})');
//     }
//   }
//
//   // ------- helpers for UI -------
//   Color _statusColor(String status) {
//     final s = status.toLowerCase();
//     if (s == 'completed' || s == 'success') return const Color(0xFF2E7D32);
//     if (s == 'pending' || s == 'processing') return const Color(0xFFF39C12);
//     return const Color(0xFFD32F2F);
//   }
//
//   IconData _statusIcon(String status) {
//     final s = status.toLowerCase();
//     if (s == 'completed' || s == 'success') return Icons.check_circle_rounded;
//     if (s == 'pending' || s == 'processing') return Icons.access_time_rounded;
//     return Icons.cancel_rounded;
//   }
//
//   Widget _statusChip(String status) {
//     final c = _statusColor(status);
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//       decoration: BoxDecoration(
//         color: c.withOpacity(.10),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: c.withOpacity(.25)),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(_statusIcon(status), size: 16, color: c),
//           const SizedBox(width: 6),
//           Text(
//             status,
//             style: TextStyle(
//               color: c,
//               fontWeight: FontWeight.w700,
//               fontSize: 12.5,
//               letterSpacing: .2,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: _surface,
//       appBar: AppBar(
//         backgroundColor: _surface,
//         elevation: 0,
//         leadingWidth: 52,
//         leading: Padding(
//           padding: const EdgeInsets.only(left: 12),
//           child: InkWell(
//             onTap: () => Navigator.pop(context),
//             borderRadius: BorderRadius.circular(24),
//             child: Container(
//               width: 36,
//               height: 36,
//               decoration: const BoxDecoration(
//                 color: _brandRed,
//                 shape: BoxShape.circle,
//               ),
//               child: const Icon(
//                 Icons.arrow_back_ios_new_rounded,
//                 size: 18,
//                 color: Colors.white,
//               ),
//             ),
//           ),
//         ),
//         title: const Text(
//           'Fund Withdraw History',
//           style: TextStyle(
//             color: Colors.black87,
//             fontWeight: FontWeight.w800,
//             fontSize: 18,
//           ),
//         ),
//         centerTitle: false,
//       ),
//       body: SafeArea(
//         child: RefreshIndicator(
//           color: _brandRed,
//           onRefresh: () async {
//             setState(() => _withdrawFuture = fetchWithdrawals());
//             await _withdrawFuture;
//           },
//           child: FutureBuilder<List<WithdrawalItem>>(
//             future: _withdrawFuture,
//             builder: (context, snapshot) {
//               if (snapshot.connectionState == ConnectionState.waiting) {
//                 return const Center(
//                   child: SizedBox(
//                     width: 28,
//                     height: 28,
//                     child: CircularProgressIndicator(
//                       strokeWidth: 3,
//                       color: _brandRed,
//                     ),
//                   ),
//                 );
//               }
//               if (snapshot.hasError) {
//                 return ListView(
//                   padding: const EdgeInsets.all(16),
//                   children: [
//                     Container(
//                       padding: const EdgeInsets.all(16),
//                       decoration: BoxDecoration(
//                         color: Colors.white,
//                         borderRadius: BorderRadius.circular(12),
//                         border: Border.all(color: const Color(0xFFECECEC)),
//                       ),
//                       child: Column(
//                         children: [
//                           const Icon(
//                             Icons.error_outline,
//                             color: _brandRed,
//                             size: 32,
//                           ),
//                           const SizedBox(height: 8),
//                           Text(
//                             'Error: ${snapshot.error}',
//                             textAlign: TextAlign.center,
//                             style: const TextStyle(
//                               color: Colors.black87,
//                               fontWeight: FontWeight.w600,
//                             ),
//                           ),
//                           const SizedBox(height: 10),
//                           ElevatedButton(
//                             onPressed: () => setState(
//                               () => _withdrawFuture = fetchWithdrawals(),
//                             ),
//                             style: ElevatedButton.styleFrom(
//                               backgroundColor: _brandRed,
//                               foregroundColor: Colors.white,
//                               elevation: 0,
//                               shape: RoundedRectangleBorder(
//                                 borderRadius: BorderRadius.circular(10),
//                               ),
//                             ),
//                             child: const Text('Retry'),
//                           ),
//                         ],
//                       ),
//                     ),
//                   ],
//                 );
//               }
//
//               final list = snapshot.data ?? [];
//               if (list.isEmpty) {
//                 return ListView(
//                   padding: const EdgeInsets.all(24),
//                   children: const [
//                     SizedBox(height: 40),
//                     Icon(Icons.receipt_long, size: 54, color: _softGrey),
//                     SizedBox(height: 12),
//                     Center(
//                       child: Text(
//                         'No withdraw history found.',
//                         style: TextStyle(
//                           color: Colors.black87,
//                           fontWeight: FontWeight.w600,
//                         ),
//                       ),
//                     ),
//                   ],
//                 );
//               }
//
//               return ListView.builder(
//                 padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
//                 itemCount: list.length,
//                 itemBuilder: (_, i) => _historyTile(list[i]),
//               );
//             },
//           ),
//         ),
//       ),
//     );
//   }
//
//   Widget _historyTile(WithdrawalItem item) {
//     final statusColor = _statusColor(item.statusText);
//
//     return Container(
//       margin: const EdgeInsets.symmetric(vertical: 8),
//       padding: const EdgeInsets.all(14),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(14),
//         border: Border.all(color: _brandRed.withOpacity(.08), width: 1),
//         boxShadow: const [
//           BoxShadow(
//             color: Color(0x14000000),
//             blurRadius: 10,
//             offset: Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         children: [
//           // top row: date + status chip
//           Row(
//             children: [
//               const Icon(Icons.event, size: 18, color: Colors.black54),
//               const SizedBox(width: 6),
//               Expanded(
//                 child: Text(
//                   item.requestDate,
//                   style: const TextStyle(
//                     fontWeight: FontWeight.w700,
//                     color: Colors.black87,
//                   ),
//                 ),
//               ),
//               _statusChip(item.statusText),
//             ],
//           ),
//           const Divider(height: 18),
//
//           // amount
//           _kvRow(
//             'Amount',
//             '₹ ${item.amount.toStringAsFixed(2)}',
//             valueStyle: const TextStyle(
//               fontSize: 16,
//               fontWeight: FontWeight.w800,
//               color: Color(0xFF2E7D32),
//             ),
//           ),
//           const SizedBox(height: 6),
//
//           // mode
//           _kvRow('Withdraw Mode', item.withdrawMode),
//
//           // UPI if any
//           if (item.upiId.isNotEmpty) ...[
//             const SizedBox(height: 6),
//             _kvRow('UPI ID', item.upiId),
//           ],
//
//           // bank details if present
//           if (item.bankName.isNotEmpty ||
//               item.accountHolderName.isNotEmpty ||
//               item.accountNumber.isNotEmpty ||
//               item.ifscCode.isNotEmpty) ...[
//             const SizedBox(height: 6),
//             _kvRow('Bank Name', item.bankName),
//             const SizedBox(height: 4),
//             _kvRow('A/C Holder', item.accountHolderName),
//             const SizedBox(height: 4),
//             _kvRow('A/C No.', item.accountNumber),
//             const SizedBox(height: 4),
//             _kvRow('IFSC Code', item.ifscCode),
//           ],
//         ],
//       ),
//     );
//   }
//
//   Widget _kvRow(String key, String value, {TextStyle? valueStyle}) {
//     return Row(
//       children: [
//         Expanded(
//           child: Text(
//             key,
//             style: const TextStyle(
//               color: _softGrey,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//         ),
//         const SizedBox(width: 8),
//         Flexible(
//           child: Text(
//             value,
//             textAlign: TextAlign.right,
//             overflow: TextOverflow.ellipsis,
//             style:
//                 valueStyle ??
//                 const TextStyle(
//                   color: Colors.black87,
//                   fontWeight: FontWeight.w700,
//                 ),
//           ),
//         ),
//       ],
//     );
//   }
// }
//
// /* --------- Model --------- */
// class WithdrawalItem {
//   final String requestDate;
//   final double amount;
//   final String fundId;
//   final String withdrawMode;
//   final String upiId;
//   final String bankName;
//   final String accountHolderName;
//   final String accountNumber;
//   final String ifscCode;
//   final String requestType;
//   final String statusText;
//
//   WithdrawalItem({
//     required this.requestDate,
//     required this.amount,
//     required this.fundId,
//     required this.withdrawMode,
//     required this.upiId,
//     required this.bankName,
//     required this.accountHolderName,
//     required this.accountNumber,
//     required this.ifscCode,
//     required this.requestType,
//     required this.statusText,
//   });
//
//   factory WithdrawalItem.fromJson(Map<String, dynamic> json) {
//     return WithdrawalItem(
//       requestDate: json['requestDate'] as String? ?? 'N/A',
//       amount: double.tryParse(json['amount']?.toString() ?? '0') ?? 0.0,
//       fundId: json['fundId'] as String? ?? '',
//       withdrawMode: json['withdrawMode'] as String? ?? 'N/A',
//       upiId: json['upiId'] as String? ?? '',
//       bankName: json['bankName'] as String? ?? '',
//       accountHolderName: json['accountHolderName'] as String? ?? '',
//       accountNumber: json['accountNumber'] as String? ?? '',
//       ifscCode: json['ifscCode'] as String? ?? '',
//       requestType: json['requestType'] as String? ?? 'N/A',
//       statusText: json['statusText'] as String? ?? 'Unknown',
//     );
//   }
// }
