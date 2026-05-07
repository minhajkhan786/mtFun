// lib/screens/two_digit_panel_screen.dart
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';
import '../../ulits/Constents.dart';

class Bid {
  final String digit; // user-entered 2-digit string (e.g. "07")
  final String amount; // per-pana points
  final String pana; // expanded pana from API

  const Bid({required this.digit, required this.amount, required this.pana});

  Bid copyWith({String? digit, String? amount, String? pana}) {
    return Bid(
      digit: digit ?? this.digit,
      amount: amount ?? this.amount,
      pana: pana ?? this.pana,
    );
  }
}

class TwoDigitPanelScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final String gameType; // "twoDigitsPanel"

  const TwoDigitPanelScreen({
    Key? key,
    required this.title,
    required this.gameId,
    this.gameType = "twoDigitsPanel",
  }) : super(key: key);

  @override
  State<TwoDigitPanelScreen> createState() => _TwoDigitPanelScreenState();
}

class _TwoDigitPanelScreenState extends State<TwoDigitPanelScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // Inputs
  final TextEditingController digitController = TextEditingController();
  final TextEditingController amountController = TextEditingController();

  // Data
  final List<Bid> _bids = <Bid>[];

  // Auth / env
  final GetStorage storage = GetStorage();
  late String accessToken;
  late String registerId;
  late bool accountStatus;
  late int walletBalance;

  static const String _deviceId = 'test_device_id_flutter';
  static const String _deviceName = 'test_device_name_flutter';

  // Toast
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();

  // Flags
  bool _isAddBidApiCalling = false;
  bool _isSubmitBidApiCalling = false;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    final num? bal = num.tryParse(userController.walletBalance.value);
    walletBalance = bal?.toInt() ?? 0;
    setState(() {});
  }

  @override
  void dispose() {
    digitController.dispose();
    amountController.dispose();
    super.dispose();
  }

  // ---------------- helpers ----------------
  void _showMessage(String msg, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _messageToShow = msg;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    setState(() => _messageToShow = null);
  }

  int get _totalPoints =>
      _bids.fold(0, (sum, b) => sum + (int.tryParse(b.amount) ?? 0));

  // ---------------- ADD (Expand panas) ----------------
  Future<void> addBid() async {
    _clearMessage();
    if (_isAddBidApiCalling || _isSubmitBidApiCalling) return;

    final String twoDigit = digitController.text.trim(); // keep "07"
    final String amountText = amountController.text.trim();

    if (twoDigit.isEmpty ||
        twoDigit.length != 2 ||
        int.tryParse(twoDigit) == null) {
      _showMessage('Enter a 2-digit number (00–99).', isError: true);
      return;
    }
    final int? perPana = int.tryParse(amountText);
    if (perPana == null || perPana < 10 || perPana > 10000) {
      _showMessage('Points must be between 10 and 10,000.', isError: true);
      return;
    }
    if (accessToken.isEmpty || registerId.isEmpty) {
      _showMessage('Auth issue — please log in again.', isError: true);
      return;
    }

    setState(() => _isAddBidApiCalling = true);

    final url = Uri.parse('${Constant.apiEndpoint}two-digits-panel-pana');
    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    // NOTE: sessionType intentionally omitted (backend error)
    final body = jsonEncode({
      "digit": twoDigit, // string to keep leading zero
      "amount": perPana,
    });

    log('[TwoDigitsPanel] Expand URL : $url');
    log('[TwoDigitsPanel] Headers    : $headers');
    log('[TwoDigitsPanel] Body       : $body');

    try {
      final resp = await http
          .post(url, headers: headers, body: body)
          .timeout(const Duration(seconds: 30));
      final map = jsonDecode(resp.body);
      log('[TwoDigitsPanel] Expand HTTP ${resp.statusCode}');
      log('[TwoDigitsPanel] Expand Resp: $map');

      if (resp.statusCode == 200 && map['status'] == true) {
        final List<dynamic> info = (map['info'] ?? []) as List<dynamic>;
        if (info.isEmpty) {
          _showMessage('No pana found for these two digits.', isError: true);
          return;
        }

        final temp = List<Bid>.from(_bids);
        int inserted = 0;

        for (final it in info) {
          final String pana = it['pana']?.toString() ?? '';
          final String panaAmount =
              it['amount']?.toString() ?? perPana.toString();
          if (pana.isEmpty) continue;

          final idx = temp.indexWhere((e) => e.pana == pana);
          if (idx >= 0) {
            temp[idx] = temp[idx].copyWith(amount: panaAmount, digit: twoDigit);
          } else {
            temp.add(Bid(digit: twoDigit, amount: panaAmount, pana: pana));
            inserted++;
          }
        }

        final int newTotal = temp.fold(
          0,
          (s, b) => s + (int.tryParse(b.amount) ?? 0),
        );
        if (walletBalance > 0 && newTotal > walletBalance) {
          _showMessage(
            'Adding this will exceed your wallet balance.',
            isError: true,
          );
          return;
        }

        setState(() {
          _bids
            ..clear()
            ..addAll(temp);
          digitController.clear();
          amountController.clear();
        });

        _showMessage(
          inserted > 0 ? 'Added $inserted pana.' : 'Amounts updated.',
          isError: false,
        );
      } else {
        _showMessage(
          map['msg']?.toString() ?? 'Failed to fetch pana.',
          isError: true,
        );
      }
    } catch (e) {
      log('[TwoDigitsPanel] Expand error: $e');
      _showMessage('Network error. Please try again later.', isError: true);
    } finally {
      if (mounted) setState(() => _isAddBidApiCalling = false);
    }
  }

  // ---------------- DELETE ----------------
  void deleteBid(int index) {
    _clearMessage();
    if (_isAddBidApiCalling || _isSubmitBidApiCalling) return;
    final removed = _bids[index].pana;
    setState(() => _bids.removeAt(index));
    _showMessage('Removed pana $removed.');
  }

  // ---------------- CONFIRM (Dialog) ----------------
  void _showConfirmationDialog() {
    _clearMessage();
    if (_bids.isEmpty) {
      _showMessage('Please add some pana before submitting.', isError: true);
      return;
    }
    if (walletBalance < _totalPoints) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final rows = _bids
        .map(
          (b) => {
            "digit": b.pana,
            "points": b.amount,
            "type": "TwoDigitsPanel",
            "pana": b.pana,
          },
        )
        .toList();

    final when = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.title,
        gameDate: when,
        bids: rows,
        totalBids: _bids.length,
        totalBidsAmount: _totalPoints,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - _totalPoints).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          setState(() => _isSubmitBidApiCalling = true);
          final ok = await _placeFinalBids();
          if (mounted) setState(() => _isSubmitBidApiCalling = false);

          if (ok && mounted) {
            await showDialog(
              context: context,
              barrierDismissible: true,
              builder: (_) => const BidSuccessDialog(),
            );
            setState(() => _bids.clear());
          } else if (mounted) {
            await showDialog(
              context: context,
              barrierDismissible: true,
              builder: (_) => BidFailureDialog(
                errorMessage: _messageToShow ?? 'Bid submission failed.',
              ),
            );
          }
        },
      ),
    );
  }

  // ---------------- SUBMIT (place-bid) ----------------
  Future<bool> _placeFinalBids() async {
    final url = '${Constant.apiEndpoint}place-bid';

    if (accessToken.isEmpty || registerId.isEmpty) {
      _showMessage('Auth issue — please log in again.', isError: true);
      return false;
    }

    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    // pana-only submit
    final List<Map<String, dynamic>> bidPayload = _bids
        .map(
          (b) => {
            "sessionType": "twoDigitsPanel",
            "digit": b.pana,
            "pana": b.pana,
            "bidAmount": int.tryParse(b.amount) ?? 0,
          },
        )
        .toList();

    final int total = bidPayload.fold(0, (s, m) => s + (m['bidAmount'] as int));

    final body = jsonEncode({
      "registerId": registerId,
      "gameId": widget.gameId,
      "bidAmount": total,
      "gameType": widget.gameType,
      "bid": bidPayload,
    });

    log('[TwoDigitsPanel] Submit URL : $url');
    log('[TwoDigitsPanel] Headers    : $headers');
    log('[TwoDigitsPanel] Body       : $body');

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: headers,
        body: body,
      );
      final map = jsonDecode(response.body);
      log('[TwoDigitsPanel] Submit HTTP ${response.statusCode}');
      log('[TwoDigitsPanel] Submit Resp: $map');

      if (response.statusCode == 200 &&
          (map['status'] == true || map['status'] == 'true')) {
        final newBal = walletBalance - total;
        await storage.write('walletBalance', newBal.toString());
        if (mounted) setState(() => walletBalance = newBal);
        _clearMessage();
        _showMessage('All bids submitted successfully!');
        return true;
      } else {
        _showMessage(
          map['msg']?.toString() ?? 'Place bid failed.',
          isError: true,
        );
        return false;
      }
    } catch (e) {
      log('[TwoDigitsPanel] Submit error: $e');
      _showMessage('Network error. Please try again later.', isError: true);
      return false;
    }
  }

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    final bool isAnyApiCalling = _isAddBidApiCalling || _isSubmitBidApiCalling;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.4,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(.08),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.arrow_back_ios_new,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
        title: Text(
          widget.title.toUpperCase(),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: .3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _WalletPill(
              amount: walletBalance.toString(),
              color: _primary,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
              children: [
                // -------- Input Card --------
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _RowLabel('Enter Two Digits'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: digitController,
                          hint: 'e.g. 07',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(2),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: amountController,
                          hint: 'Enter Amount',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(5),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isAnyApiCalling ? null : addBid,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isAnyApiCalling
                                  ? Colors.grey
                                  : _primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                            child: _isAddBidApiCalling
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Text(
                                    "ADD BID",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // -------- Bids Added --------
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bids Added',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade900,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Pana',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Points',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 36),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_bids.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No bids yet',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        else
                          ..._bids.asMap().entries.map((e) {
                            final i = e.key;
                            final b = e.value;
                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(_radius),
                                border: Border.all(color: _border),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        b.pana,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        b.amount,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        color: _primary,
                                      ),
                                      onPressed: isAnyApiCalling
                                          ? null
                                          : () => deleteBid(i),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // -------- Sticky Bottom Bar --------
            if (_bids.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  color: _bg,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                  child: Row(
                    children: [
                      _StatChip(title: 'Bids', value: '${_bids.length}'),
                      const SizedBox(width: 10),
                      _StatChip(title: 'Points', value: '$_totalPoints'),
                      const Spacer(),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: isAnyApiCalling
                              ? null
                              : _showConfirmationDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isAnyApiCalling
                                ? Colors.grey
                                : _primary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(_radius),
                            ),
                          ),
                          child: _isSubmitBidApiCalling
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation(
                                      Colors.white,
                                    ),
                                  ),
                                )
                              : const Text(
                                  'SUBMIT',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            if (_messageToShow != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedMessageBar(
                  key: _messageBarKey,
                  message: _messageToShow!,
                  isError: _isErrorForMessage,
                  onDismissed: _clearMessage,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ================= Reusable UI widgets ================= */

class _WalletPill extends StatelessWidget {
  final String amount;
  final Color color;
  const _WalletPill({required this.amount, required this.color, super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
      border: Border.all(color: const Color(0xFFF1F1F1)),
    ),
    child: Row(
      children: [
        Icon(Icons.account_balance_wallet_rounded, color: color, size: 18),
        const SizedBox(width: 6),
        Text(
          '₹$amount',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  final Widget child;
  final double radius;
  const _Card({required this.child, required this.radius, super.key});
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 12,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
}

class _CapsuleField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final double radius;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  const _CapsuleField({
    required this.controller,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.inputFormatters,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final base = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
    );
    final focused = base.copyWith(
      borderSide: const BorderSide(color: Color(0xFF9CA3AF), width: 2),
    );

    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      cursorColor: const Color(0xFF9CA3AF),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        enabledBorder: base,
        focusedBorder: focused,
        border: base,
      ),
    );
  }
}

class _RowLabel extends StatelessWidget {
  final String text;
  const _RowLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontWeight: FontWeight.w700));
}

class _StatChip extends StatelessWidget {
  final String title;
  final String value;
  const _StatChip({required this.title, required this.value, super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE5E7EB)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.05),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF6B7280),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ],
    ),
  );
}
