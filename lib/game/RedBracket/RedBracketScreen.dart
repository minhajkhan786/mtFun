// lib/screens/red_bracket_board_screen.dart
import 'dart:async';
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

enum BracketType { half, full }

class RedBracketBoardScreen extends StatefulWidget {
  final String screenTitle;
  final int gameId;
  final String gameType; // "redBracket"

  const RedBracketBoardScreen({
    Key? key,
    required this.screenTitle,
    required this.gameId,
    required this.gameType,
  }) : super(key: key);

  @override
  State<RedBracketBoardScreen> createState() => _RedBracketBoardScreenState();
}

class _RedBracketBoardScreenState extends State<RedBracketBoardScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  final TextEditingController _amountController = TextEditingController();

  // entries: { digit: "xy", points: "nn", source: "HALF" | "FULL" }
  final List<Map<String, String>> _bids = [];
  BracketType _bracketType = BracketType.half;

  final GetStorage _storage = GetStorage();

  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;
  int _walletBalance = 0;

  bool _isBusy = false;

  String get _deviceId =>
      _storage.read('deviceId')?.toString() ?? 'device_red_bracket';
  String get _deviceName =>
      _storage.read('deviceName')?.toString() ?? 'RedBracketScreen';

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // Message bar
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _initAuthAndWallet();
  }

  Future<void> _initAuthAndWallet() async {
    _accessToken = _storage.read('accessToken')?.toString() ?? '';
    _registerId = _storage.read('registerId')?.toString() ?? '';
    _accountStatus = userController.accountStatus.value;

    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountController.dispose();
    _dismissTimer?.cancel();
    super.dispose();
  }

  // ---------------- message bar ----------------
  void _showMessage(String msg, {bool isError = false}) {
    _dismissTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = msg;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _dismissTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _messageToShow = null);
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    setState(() => _messageToShow = null);
  }

  // ---------------- helpers ----------------
  int _getTotalPoints() =>
      _bids.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));

  void _mergeOrAdd(String digit, int amount, String source) {
    final i = _bids.indexWhere(
      (b) => b['digit'] == digit && b['source'] == source,
    );
    if (i >= 0) {
      final cur = int.tryParse(_bids[i]['points'] ?? '0') ?? 0;
      _bids[i]['points'] = (cur + amount).toString();
    } else {
      _bids.add({
        'digit': digit,
        'points': amount.toString(),
        'source': source,
      });
    }
  }

  // ---------------- ADD (expand) ----------------
  Future<void> _addBid() async {
    if (_isBusy) return;
    _clearMessage();

    final txt = _amountController.text.trim();
    final int? amt = int.tryParse(txt);
    if (amt == null || amt < 10 || amt > 10000) {
      _showMessage('Amount must be between 10 and 10000.', isError: true);
      return;
    }

    if (_accessToken.isEmpty) {
      _showMessage(
        'Authentication issue — please log in again.',
        isError: true,
      );
      return;
    }

    final String typeForApi = _bracketType == BracketType.half
        ? 'halfBracket'
        : 'fullBracket'; // change here if API expects different keys
    final String sourceLabel = _bracketType == BracketType.half
        ? 'HALF'
        : 'FULL';

    final String base = Constant.apiEndpoint.endsWith('/')
        ? Constant.apiEndpoint
        : '${Constant.apiEndpoint}/';
    final String url = '${base}red-bracket-jodi';

    setState(() => _isBusy = true);
    try {
      final resp = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_accessToken',
          'deviceId': _deviceId,
          'deviceName': _deviceName,
          'accessStatus': _accountStatus ? '1' : '0',
        },
        body: jsonEncode({'type': typeForApi, 'amount': amt}),
      );

      final Map<String, dynamic> data = json.decode(resp.body);
      log('[RedBracket] expand HTTP ${resp.statusCode}');
      log('[RedBracket] expand resp: $data');

      if (resp.statusCode == 200 && data['status'] == true) {
        final List<dynamic> info = data['info'] ?? [];
        if (info.isEmpty) {
          _showMessage(
            'No jodi/panna received from the server.',
            isError: true,
          );
        } else {
          // Wallet guard: tentative total check
          final temp = List<Map<String, String>>.from(_bids);
          for (final it in info) {
            final d = it['pana']?.toString() ?? '';
            final a = int.tryParse(it['amount']?.toString() ?? '0') ?? 0;
            if (d.isEmpty || a <= 0) continue;
            final idx = temp.indexWhere(
              (e) => e['digit'] == d && e['source'] == sourceLabel,
            );
            if (idx >= 0) {
              final cur = int.tryParse(temp[idx]['points'] ?? '0') ?? 0;
              temp[idx]['points'] = (cur + a).toString();
            } else {
              temp.add({
                'digit': d,
                'points': a.toString(),
                'source': sourceLabel,
              });
            }
          }
          final newTotal = temp.fold(
            0,
            (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0),
          );
          if (_walletBalance > 0 && newTotal > _walletBalance) {
            _showMessage(
              'Adding this will exceed your wallet balance.',
              isError: true,
            );
          } else {
            setState(() {
              for (final it in info) {
                final d = it['pana']?.toString() ?? '';
                final a = int.tryParse(it['amount']?.toString() ?? '0') ?? 0;
                if (d.isNotEmpty && a > 0) _mergeOrAdd(d, a, sourceLabel);
              }
              _amountController.clear();
            });
            _showMessage('Bids added successfully.', isError: false);
          }
        }
      } else {
        _showMessage(data['msg']?.toString() ?? 'Add failed.', isError: true);
      }
    } catch (e) {
      _showMessage('Network error. Please try again later.', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _removeBid(int index) {
    if (_isBusy) return;
    final removed = _bids[index]['digit'];
    setState(() => _bids.removeAt(index));
    _showMessage('Removed $removed.');
  }

  // ---------------- SUBMIT ----------------
  void _openConfirmDialog() {
    _clearMessage();
    if (_isBusy) return;

    if (_bids.isEmpty) {
      _showMessage('Please add at least one bid first.', isError: true);
      return;
    }

    final total = _getTotalPoints();
    if (_walletBalance < total) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    // Dialog rows
    final bidsForDialog = _bids
        .map(
          (b) => {
            'digit': b['digit']!,
            'pana': b['digit']!,
            'points': b['points']!,
            'type': 'RED BRACKET (${b['source']})',
            'jodi': b['digit']!,
          },
        )
        .toList();

    final when = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.screenTitle,
        gameDate: when,
        bids: bidsForDialog,
        totalBids: bidsForDialog.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          setState(() => _isBusy = true);
          final ok = await _submitBids(total);
          if (ok) setState(() => _bids.clear());
          if (mounted) setState(() => _isBusy = false);
        },
      ),
    );
  }

  Future<bool> _submitBids(int totalPoints) async {
    if (_accessToken.isEmpty || _registerId.isEmpty) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Authentication issue — please log in again.',
        ),
      );
      return false;
    }

    final payload = {
      "registerId": _registerId,
      "gameId": widget.gameId,
      "bidAmount": totalPoints,
      "gameType": "redBracket",
      "bid": _bids
          .map(
            (b) => {
              "sessionType": "redBracket",
              "digit": b['digit'],
              "pana": b['digit'],
              "bidAmount": int.tryParse(b['points'] ?? '0') ?? 0,
            },
          )
          .toList(),
    };

    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_accessToken',
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': _accountStatus ? '1' : '0',
    };

    log('[RedBracket] place-bid headers: $headers');
    log('[RedBracket] place-bid body: $payload');

    try {
      final uri = Uri.parse(
        '${Constant.apiEndpoint}${Constant.apiEndpoint.endsWith('/') ? '' : '/'}place-bid',
      );
      final resp = await http.post(
        uri,
        headers: headers,
        body: jsonEncode(payload),
      );
      final Map<String, dynamic> data = json.decode(resp.body);

      log('[RedBracket] place-bid HTTP ${resp.statusCode}');
      log('[RedBracket] place-bid resp: $data');

      if (resp.statusCode == 200 &&
          (data['status'] == true || data['status'] == 'true')) {
        final dynamic serverBal = data['updatedWalletBalance'];
        final int newBal =
            int.tryParse(serverBal?.toString() ?? '') ??
            (_walletBalance - totalPoints);

        await _storage.write('walletBalance', newBal.toString());
        userController.walletBalance.value = newBal.toString();
        setState(() => _walletBalance = newBal);

        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );
        _clearMessage();
        return true;
      } else {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(
            errorMessage:
                data['msg']?.toString() ??
                'Place bid failed. Please try again later.',
          ),
        );
        return false;
      }
    } catch (e) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Network error. Please check your internet connection.',
        ),
      );
      return false;
    }
  }

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    final totalBids = _bids.length;
    final totalPoints = _getTotalPoints();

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
          widget.screenTitle,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _WalletPill(
              amount: _walletBalance.toString(),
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
                        _RowLabel('Bracket Type'),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _ChipToggle(
                              label: 'Half Bracket',
                              selected: _bracketType == BracketType.half,
                              onTap: () {
                                setState(() => _bracketType = BracketType.half);
                                _clearMessage();
                              },
                              radius: _radius,
                            ),
                            const SizedBox(width: 10),
                            _ChipToggle(
                              label: 'Full Bracket',
                              selected: _bracketType == BracketType.full,
                              onTap: () {
                                setState(() => _bracketType = BracketType.full);
                                _clearMessage();
                              },
                              radius: _radius,
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        _RowLabel('Enter Amount'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _amountController,
                          hint: 'Enter Amount',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(5),
                          ],
                          enabled: !_isBusy,
                          onTap: _clearMessage,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isBusy ? null : _addBid,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isBusy ? Colors.grey : _primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                            child: _isBusy
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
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
                                'Digit',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Amount',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Type',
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
                              'No Bids Placed',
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
                                        b['digit'] ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        b['points'] ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text('RED ${b['source'] ?? ''}'),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        color: _primary,
                                      ),
                                      onPressed: _isBusy
                                          ? null
                                          : () => _removeBid(i),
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
                      _StatChip(title: 'Bids', value: '$totalBids'),
                      const SizedBox(width: 10),
                      _StatChip(title: 'Total', value: '$totalPoints'),
                      const Spacer(),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: (_isBusy || _bids.isEmpty)
                              ? null
                              : _openConfirmDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: (_isBusy || _bids.isEmpty)
                                ? Colors.grey
                                : _primary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(_radius),
                            ),
                          ),
                          child: _isBusy
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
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
  final bool enabled;
  final VoidCallback? onTap;

  const _CapsuleField({
    required this.controller,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.inputFormatters,
    this.enabled = true,
    this.onTap,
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
      enabled: enabled,
      onTap: onTap,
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

class _ChipToggle extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double radius;
  const _ChipToggle({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(radius),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFFFE5E5) : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? const Color(0xFFE53935) : const Color(0xFFE5E7EB),
          width: 1.5,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: selected ? const Color(0xFFE53935) : Colors.black87,
        ),
      ),
    ),
  );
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

// // lib/screens/red_bracket_board_screen.dart
// import 'dart:async';
// import 'dart:convert';
// import 'dart:developer';
//
// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:get/get.dart';
// import 'package:get_storage/get_storage.dart';
// import 'package:http/http.dart' as http;
// import 'package:intl/intl.dart';
//
// import '../../Helper/UserController.dart';
// import '../../components/AnimatedMessageBar.dart';
// import '../../components/BidConfirmationDialog.dart';
// import '../../components/BidFailureDialog.dart';
// import '../../components/BidSuccessDialog.dart';
// import '../../ulits/Constents.dart';
//
// enum BracketType { half, full }
//
// class RedBracketBoardScreen extends StatefulWidget {
//   final String screenTitle;
//   final int gameId;
//   final String gameType; // "redBracket"
//
//   const RedBracketBoardScreen({
//     Key? key,
//     required this.screenTitle,
//     required this.gameId,
//     required this.gameType,
//   }) : super(key: key);
//
//   @override
//   State<RedBracketBoardScreen> createState() => _RedBracketBoardScreenState();
// }
//
// class _RedBracketBoardScreenState extends State<RedBracketBoardScreen> {
//   // ---------- Theme ----------
//   final Color _bg = const Color(0xFFF6F7FB);
//   final Color _muted = const Color(0xFF6B7280);
//   final Color _border = const Color(0xFFE5E7EB);
//   final Color _primary = const Color(0xFFE53935);
//   final double _radius = 22;
//
//   final TextEditingController _amountController = TextEditingController();
//
//   // entries: { digit: "xy", points: "nn", source: "HALF" | "FULL" }
//   final List<Map<String, String>> _bids = [];
//   BracketType _bracketType = BracketType.half;
//
//   final GetStorage _storage = GetStorage();
//
//   String _accessToken = '';
//   String _registerId = '';
//   bool _accountStatus = false;
//   int _walletBalance = 0;
//
//   bool _isBusy = false;
//
//   String get _deviceId =>
//       _storage.read('deviceId')?.toString() ?? 'device_red_bracket';
//   String get _deviceName =>
//       _storage.read('deviceName')?.toString() ?? 'RedBracketScreen';
//
//   final UserController userController = Get.isRegistered<UserController>()
//       ? Get.find<UserController>()
//       : Get.put(UserController());
//
//   // Message bar
//   String? _messageToShow;
//   bool _isErrorForMessage = false;
//   Key _messageBarKey = UniqueKey();
//   Timer? _dismissTimer;
//
//   @override
//   void initState() {
//     super.initState();
//     _initAuthAndWallet();
//   }
//
//   Future<void> _initAuthAndWallet() async {
//     _accessToken = _storage.read('accessToken')?.toString() ?? '';
//     _registerId = _storage.read('registerId')?.toString() ?? '';
//     _accountStatus = userController.accountStatus.value;
//
//     final num? bal = num.tryParse(userController.walletBalance.value);
//     _walletBalance = bal?.toInt() ?? 0;
//     if (mounted) setState(() {});
//   }
//
//   @override
//   void dispose() {
//     _amountController.dispose();
//     _dismissTimer?.cancel();
//     super.dispose();
//   }
//
//   // ---------------- message bar ----------------
//   void _showMessage(String msg, {bool isError = false}) {
//     _dismissTimer?.cancel();
//     if (!mounted) return;
//     setState(() {
//       _messageToShow = msg;
//       _isErrorForMessage = isError;
//       _messageBarKey = UniqueKey();
//     });
//     _dismissTimer = Timer(const Duration(seconds: 3), () {
//       if (mounted) setState(() => _messageToShow = null);
//     });
//   }
//
//   void _clearMessage() {
//     if (!mounted) return;
//     setState(() => _messageToShow = null);
//   }
//
//   // ---------------- helpers ----------------
//   int _getTotalPoints() =>
//       _bids.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));
//
//   void _mergeOrAdd(String digit, int amount, String source) {
//     final i = _bids.indexWhere(
//       (b) => b['digit'] == digit && b['source'] == source,
//     );
//     if (i >= 0) {
//       final cur = int.tryParse(_bids[i]['points'] ?? '0') ?? 0;
//       _bids[i]['points'] = (cur + amount).toString();
//     } else {
//       _bids.add({
//         'digit': digit,
//         'points': amount.toString(),
//         'source': source,
//       });
//     }
//   }
//
//   // ---------------- ADD (expand) ----------------
//   Future<void> _addBid() async {
//     if (_isBusy) return;
//     _clearMessage();
//
//     final txt = _amountController.text.trim();
//     final int? amt = int.tryParse(txt);
//     if (amt == null || amt < 10 || amt > 10000) {
//       _showMessage('Amount 10–10000 ke beech do.', isError: true);
//       return;
//     }
//
//     if (_accessToken.isEmpty) {
//       _showMessage('Auth issue — login dobara karo.', isError: true);
//       return;
//     }
//
//     final String typeForApi = _bracketType == BracketType.half
//         ? 'halfBracket'
//         : 'fullBracket'; // change here if API expects different keys
//     final String sourceLabel = _bracketType == BracketType.half
//         ? 'HALF'
//         : 'FULL';
//
//     final String base = Constant.apiEndpoint.endsWith('/')
//         ? Constant.apiEndpoint
//         : '${Constant.apiEndpoint}/';
//     final String url = '${base}red-bracket-jodi';
//
//     setState(() => _isBusy = true);
//     try {
//       final resp = await http.post(
//         Uri.parse(url),
//         headers: {
//           'Content-Type': 'application/json',
//           'Authorization': 'Bearer $_accessToken',
//           'deviceId': _deviceId,
//           'deviceName': _deviceName,
//           'accessStatus': _accountStatus ? '1' : '0',
//         },
//         body: jsonEncode({'type': typeForApi, 'amount': amt}),
//       );
//
//       final Map<String, dynamic> data = json.decode(resp.body);
//       log('[RedBracket] expand HTTP ${resp.statusCode}');
//       log('[RedBracket] expand resp: $data');
//
//       if (resp.statusCode == 200 && data['status'] == true) {
//         final List<dynamic> info = data['info'] ?? [];
//         if (info.isEmpty) {
//           _showMessage('Server se koi jodi/pana nahi aaya.', isError: true);
//         } else {
//           // Wallet guard: tentative total check
//           final temp = List<Map<String, String>>.from(_bids);
//           for (final it in info) {
//             final d = it['pana']?.toString() ?? '';
//             final a = int.tryParse(it['amount']?.toString() ?? '0') ?? 0;
//             if (d.isEmpty || a <= 0) continue;
//             final idx = temp.indexWhere(
//               (e) => e['digit'] == d && e['source'] == sourceLabel,
//             );
//             if (idx >= 0) {
//               final cur = int.tryParse(temp[idx]['points'] ?? '0') ?? 0;
//               temp[idx]['points'] = (cur + a).toString();
//             } else {
//               temp.add({
//                 'digit': d,
//                 'points': a.toString(),
//                 'source': sourceLabel,
//               });
//             }
//           }
//           final newTotal = temp.fold(
//             0,
//             (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0),
//           );
//           if (_walletBalance > 0 && newTotal > _walletBalance) {
//             _showMessage(
//               'Itna add karoge to total wallet se zyada ho jayega.',
//               isError: true,
//             );
//           } else {
//             setState(() {
//               for (final it in info) {
//                 final d = it['pana']?.toString() ?? '';
//                 final a = int.tryParse(it['amount']?.toString() ?? '0') ?? 0;
//                 if (d.isNotEmpty && a > 0) _mergeOrAdd(d, a, sourceLabel);
//               }
//               _amountController.clear();
//             });
//             _showMessage('Bids add ho gaye.', isError: false);
//           }
//         }
//       } else {
//         _showMessage(data['msg']?.toString() ?? 'Add failed.', isError: true);
//       }
//     } catch (e) {
//       _showMessage('Network error. Thodi der baad try karo.', isError: true);
//     } finally {
//       if (mounted) setState(() => _isBusy = false);
//     }
//   }
//
//   void _removeBid(int index) {
//     if (_isBusy) return;
//     final removed = _bids[index]['digit'];
//     setState(() => _bids.removeAt(index));
//     _showMessage('Removed $removed.');
//   }
//
//   // ---------------- SUBMIT ----------------
//   void _openConfirmDialog() {
//     _clearMessage();
//     if (_isBusy) return;
//
//     if (_bids.isEmpty) {
//       _showMessage('Pehle kuch bids add karo.', isError: true);
//       return;
//     }
//
//     final total = _getTotalPoints();
//     if (_walletBalance < total) {
//       _showMessage('Wallet balance kam hai.', isError: true);
//       return;
//     }
//
//     // Dialog rows
//     final bidsForDialog = _bids
//         .map(
//           (b) => {
//             'digit': b['digit']!,
//             'pana': b['digit']!,
//             'points': b['points']!,
//             'type': 'RED BRACKET (${b['source']})',
//             'jodi': b['digit']!,
//           },
//         )
//         .toList();
//
//     final when = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
//
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (_) => BidConfirmationDialog(
//         gameTitle: widget.screenTitle,
//         gameDate: when,
//         bids: bidsForDialog,
//         totalBids: bidsForDialog.length,
//         totalBidsAmount: total,
//         walletBalanceBeforeDeduction: _walletBalance,
//         walletBalanceAfterDeduction: (_walletBalance - total).toString(),
//         gameId: widget.gameId.toString(),
//         gameType: widget.gameType,
//         onConfirm: () async {
//           setState(() => _isBusy = true);
//           final ok = await _submitBids(total);
//           if (ok) setState(() => _bids.clear());
//           if (mounted) setState(() => _isBusy = false);
//         },
//       ),
//     );
//   }
//
//   Future<bool> _submitBids(int totalPoints) async {
//     if (_accessToken.isEmpty || _registerId.isEmpty) {
//       await showDialog(
//         context: context,
//         barrierDismissible: false,
//         builder: (_) => const BidFailureDialog(
//           errorMessage: 'Auth issue — login dobara karo.',
//         ),
//       );
//       return false;
//     }
//
//     final payload = {
//       "registerId": _registerId,
//       "gameId": widget.gameId,
//       "bidAmount": totalPoints,
//       "gameType": "redBracket",
//       "bid": _bids
//           .map(
//             (b) => {
//               "sessionType": "redBracket",
//               "digit": b['digit'],
//               "pana": b['digit'],
//               "bidAmount": int.tryParse(b['points'] ?? '0') ?? 0,
//             },
//           )
//           .toList(),
//     };
//
//     final headers = {
//       'Content-Type': 'application/json',
//       'Authorization': 'Bearer $_accessToken',
//       'deviceId': _deviceId,
//       'deviceName': _deviceName,
//       'accessStatus': _accountStatus ? '1' : '0',
//     };
//
//     log('[RedBracket] place-bid headers: $headers');
//     log('[RedBracket] place-bid body: $payload');
//
//     try {
//       final uri = Uri.parse(
//         '${Constant.apiEndpoint}${Constant.apiEndpoint.endsWith('/') ? '' : '/'}place-bid',
//       );
//       final resp = await http.post(
//         uri,
//         headers: headers,
//         body: jsonEncode(payload),
//       );
//       final Map<String, dynamic> data = json.decode(resp.body);
//
//       log('[RedBracket] place-bid HTTP ${resp.statusCode}');
//       log('[RedBracket] place-bid resp: $data');
//
//       if (resp.statusCode == 200 &&
//           (data['status'] == true || data['status'] == 'true')) {
//         final dynamic serverBal = data['updatedWalletBalance'];
//         final int newBal =
//             int.tryParse(serverBal?.toString() ?? '') ??
//             (_walletBalance - totalPoints);
//
//         await _storage.write('walletBalance', newBal.toString());
//         userController.walletBalance.value = newBal.toString();
//         setState(() => _walletBalance = newBal);
//
//         await showDialog(
//           context: context,
//           barrierDismissible: false,
//           builder: (_) => const BidSuccessDialog(),
//         );
//         _clearMessage();
//         return true;
//       } else {
//         await showDialog(
//           context: context,
//           barrierDismissible: false,
//           builder: (_) => BidFailureDialog(
//             errorMessage:
//                 data['msg']?.toString() ??
//                 'Place bid failed. Please try again later.',
//           ),
//         );
//         return false;
//       }
//     } catch (e) {
//       await showDialog(
//         context: context,
//         barrierDismissible: false,
//         builder: (_) => const BidFailureDialog(
//           errorMessage: 'Network error. Internet check karo.',
//         ),
//       );
//       return false;
//     }
//   }
//
//   // ---------------- UI ----------------
//   @override
//   Widget build(BuildContext context) {
//     final totalBids = _bids.length;
//     final totalPoints = _getTotalPoints();
//
//     return Scaffold(
//       backgroundColor: _bg,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0.4,
//         leadingWidth: 56,
//         leading: Padding(
//           padding: const EdgeInsets.only(left: 12),
//           child: InkWell(
//             borderRadius: BorderRadius.circular(24),
//             onTap: () => Navigator.pop(context),
//             child: Container(
//               width: 36,
//               height: 36,
//               decoration: BoxDecoration(
//                 color: _primary,
//                 shape: BoxShape.circle,
//                 boxShadow: [
//                   BoxShadow(
//                     color: Colors.black.withOpacity(.08),
//                     blurRadius: 6,
//                     offset: const Offset(0, 3),
//                   ),
//                 ],
//               ),
//               child: const Icon(
//                 Icons.arrow_back_ios_new,
//                 color: Colors.white,
//                 size: 18,
//               ),
//             ),
//           ),
//         ),
//         title: Text(
//           widget.screenTitle,
//           style: const TextStyle(
//             color: Colors.black,
//             fontSize: 16,
//             fontWeight: FontWeight.w700,
//           ),
//         ),
//         actions: [
//           Padding(
//             padding: const EdgeInsets.only(right: 12),
//             child: _WalletPill(
//               amount: _walletBalance.toString(),
//               color: _primary,
//             ),
//           ),
//         ],
//       ),
//       body: SafeArea(
//         child: Stack(
//           children: [
//             ListView(
//               padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
//               children: [
//                 // -------- Input Card --------
//                 _Card(
//                   radius: _radius,
//                   child: Padding(
//                     padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         _RowLabel('Bracket Type'),
//                         const SizedBox(height: 10),
//                         Row(
//                           children: [
//                             _ChipToggle(
//                               label: 'Half Bracket',
//                               selected: _bracketType == BracketType.half,
//                               onTap: () {
//                                 setState(() => _bracketType = BracketType.half);
//                                 _clearMessage();
//                               },
//                               radius: _radius,
//                             ),
//                             const SizedBox(width: 10),
//                             _ChipToggle(
//                               label: 'Full Bracket',
//                               selected: _bracketType == BracketType.full,
//                               onTap: () {
//                                 setState(() => _bracketType = BracketType.full);
//                                 _clearMessage();
//                               },
//                               radius: _radius,
//                             ),
//                           ],
//                         ),
//
//                         const SizedBox(height: 16),
//                         _RowLabel('Enter Amount'),
//                         const SizedBox(height: 8),
//                         _CapsuleField(
//                           controller: _amountController,
//                           hint: 'Enter Amount',
//                           radius: _radius,
//                           keyboardType: TextInputType.number,
//                           inputFormatters: [
//                             FilteringTextInputFormatter.digitsOnly,
//                             LengthLimitingTextInputFormatter(5),
//                           ],
//                           enabled: !_isBusy,
//                           onTap: _clearMessage,
//                         ),
//                         const SizedBox(height: 16),
//                         SizedBox(
//                           height: 46,
//                           width: double.infinity,
//                           child: ElevatedButton(
//                             onPressed: _isBusy ? null : _addBid,
//                             style: ElevatedButton.styleFrom(
//                               backgroundColor: _isBusy ? Colors.grey : _primary,
//                               elevation: 0,
//                               shape: RoundedRectangleBorder(
//                                 borderRadius: BorderRadius.circular(_radius),
//                               ),
//                             ),
//                             child: _isBusy
//                                 ? const SizedBox(
//                                     height: 20,
//                                     width: 20,
//                                     child: CircularProgressIndicator(
//                                       strokeWidth: 2,
//                                       valueColor: AlwaysStoppedAnimation(
//                                         Colors.white,
//                                       ),
//                                     ),
//                                   )
//                                 : const Text(
//                                     "ADD BID",
//                                     style: TextStyle(
//                                       color: Colors.white,
//                                       fontWeight: FontWeight.w700,
//                                     ),
//                                   ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//
//                 const SizedBox(height: 14),
//
//                 // -------- Bids Added --------
//                 _Card(
//                   radius: _radius,
//                   child: Padding(
//                     padding: const EdgeInsets.all(14),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text(
//                           'Bids Added',
//                           style: TextStyle(
//                             fontSize: 15.5,
//                             fontWeight: FontWeight.w700,
//                             color: Colors.grey.shade900,
//                           ),
//                         ),
//                         const SizedBox(height: 12),
//                         Row(
//                           children: [
//                             Expanded(
//                               child: Text(
//                                 'Digit',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w700,
//                                   color: _muted,
//                                 ),
//                               ),
//                             ),
//                             Expanded(
//                               child: Text(
//                                 'Amount',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w700,
//                                   color: _muted,
//                                 ),
//                               ),
//                             ),
//                             Expanded(
//                               child: Text(
//                                 'Type',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w700,
//                                   color: _muted,
//                                 ),
//                               ),
//                             ),
//                             const SizedBox(width: 36),
//                           ],
//                         ),
//                         const SizedBox(height: 8),
//                         if (_bids.isEmpty)
//                           Padding(
//                             padding: const EdgeInsets.symmetric(vertical: 12),
//                             child: Text(
//                               'No Bids Placed',
//                               style: TextStyle(color: _muted),
//                             ),
//                           )
//                         else
//                           ..._bids.asMap().entries.map((e) {
//                             final i = e.key;
//                             final b = e.value;
//                             return Container(
//                               margin: const EdgeInsets.symmetric(vertical: 6),
//                               decoration: BoxDecoration(
//                                 color: Colors.white,
//                                 borderRadius: BorderRadius.circular(_radius),
//                                 border: Border.all(color: _border),
//                               ),
//                               child: ListTile(
//                                 contentPadding: const EdgeInsets.symmetric(
//                                   horizontal: 16,
//                                   vertical: 6,
//                                 ),
//                                 title: Row(
//                                   children: [
//                                     Expanded(
//                                       child: Text(
//                                         b['digit'] ?? '',
//                                         style: const TextStyle(
//                                           fontWeight: FontWeight.w700,
//                                         ),
//                                       ),
//                                     ),
//                                     Expanded(
//                                       child: Text(
//                                         b['points'] ?? '',
//                                         style: const TextStyle(
//                                           fontWeight: FontWeight.w700,
//                                         ),
//                                       ),
//                                     ),
//                                     Expanded(
//                                       child: Text('RED ${b['source'] ?? ''}'),
//                                     ),
//                                     IconButton(
//                                       icon: Icon(
//                                         Icons.delete_outline,
//                                         color: _primary,
//                                       ),
//                                       onPressed: _isBusy
//                                           ? null
//                                           : () => _removeBid(i),
//                                     ),
//                                   ],
//                                 ),
//                               ),
//                             );
//                           }),
//                       ],
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//
//             // -------- Sticky Bottom Bar --------
//             if (_bids.isNotEmpty)
//               Positioned(
//                 left: 0,
//                 right: 0,
//                 bottom: 0,
//                 child: Container(
//                   color: _bg,
//                   padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
//                   child: Row(
//                     children: [
//                       _StatChip(title: 'Bids', value: '$totalBids'),
//                       const SizedBox(width: 10),
//                       _StatChip(title: 'Total', value: '$totalPoints'),
//                       const Spacer(),
//                       SizedBox(
//                         height: 46,
//                         child: ElevatedButton(
//                           onPressed: (_isBusy || _bids.isEmpty)
//                               ? null
//                               : _openConfirmDialog,
//                           style: ElevatedButton.styleFrom(
//                             backgroundColor: (_isBusy || _bids.isEmpty)
//                                 ? Colors.grey
//                                 : _primary,
//                             elevation: 0,
//                             padding: const EdgeInsets.symmetric(horizontal: 22),
//                             shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(_radius),
//                             ),
//                           ),
//                           child: _isBusy
//                               ? const SizedBox(
//                                   height: 20,
//                                   width: 20,
//                                   child: CircularProgressIndicator(
//                                     strokeWidth: 2,
//                                     valueColor: AlwaysStoppedAnimation(
//                                       Colors.white,
//                                     ),
//                                   ),
//                                 )
//                               : const Text(
//                                   'SUBMIT',
//                                   style: TextStyle(
//                                     color: Colors.white,
//                                     fontWeight: FontWeight.w800,
//                                   ),
//                                 ),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//
//             if (_messageToShow != null)
//               Positioned(
//                 top: 0,
//                 left: 0,
//                 right: 0,
//                 child: AnimatedMessageBar(
//                   key: _messageBarKey,
//                   message: _messageToShow!,
//                   isError: _isErrorForMessage,
//                   onDismissed: _clearMessage,
//                 ),
//               ),
//           ],
//         ),
//       ),
//     );
//   }
// }
//
// /* ================= Reusable UI widgets ================= */
//
// class _WalletPill extends StatelessWidget {
//   final String amount;
//   final Color color;
//   const _WalletPill({required this.amount, required this.color, super.key});
//
//   @override
//   Widget build(BuildContext context) => Container(
//     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
//     decoration: BoxDecoration(
//       color: Colors.white,
//       borderRadius: BorderRadius.circular(999),
//       boxShadow: [
//         BoxShadow(
//           color: Colors.black.withOpacity(0.06),
//           blurRadius: 8,
//           offset: const Offset(0, 3),
//         ),
//       ],
//       border: Border.all(color: const Color(0xFFF1F1F1)),
//     ),
//     child: Row(
//       children: [
//         Icon(Icons.account_balance_wallet_rounded, color: color, size: 18),
//         const SizedBox(width: 6),
//         Text(
//           '₹$amount',
//           style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
//         ),
//       ],
//     ),
//   );
// }
//
// class _Card extends StatelessWidget {
//   final Widget child;
//   final double radius;
//   const _Card({required this.child, required this.radius, super.key});
//   @override
//   Widget build(BuildContext context) => Container(
//     decoration: BoxDecoration(
//       color: Colors.white,
//       borderRadius: BorderRadius.circular(radius),
//       boxShadow: [
//         BoxShadow(
//           color: Colors.black.withOpacity(0.06),
//           blurRadius: 12,
//           offset: const Offset(0, 6),
//         ),
//       ],
//     ),
//     child: child,
//   );
// }
//
// class _CapsuleField extends StatelessWidget {
//   final TextEditingController controller;
//   final String hint;
//   final double radius;
//   final TextInputType? keyboardType;
//   final List<TextInputFormatter>? inputFormatters;
//   final bool enabled;
//   final VoidCallback? onTap;
//
//   const _CapsuleField({
//     required this.controller,
//     required this.hint,
//     required this.radius,
//     this.keyboardType,
//     this.inputFormatters,
//     this.enabled = true,
//     this.onTap,
//     super.key,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     final base = OutlineInputBorder(
//       borderRadius: BorderRadius.circular(radius),
//       borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
//     );
//     final focused = base.copyWith(
//       borderSide: const BorderSide(color: Color(0xFF9CA3AF), width: 2),
//     );
//
//     return TextField(
//       controller: controller,
//       keyboardType: keyboardType,
//       inputFormatters: inputFormatters,
//       cursorColor: const Color(0xFF9CA3AF),
//       enabled: enabled,
//       onTap: onTap,
//       decoration: InputDecoration(
//         hintText: hint,
//         hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
//         filled: true,
//         fillColor: Colors.white,
//         contentPadding: const EdgeInsets.symmetric(
//           horizontal: 16,
//           vertical: 14,
//         ),
//         enabledBorder: base,
//         focusedBorder: focused,
//         border: base,
//       ),
//     );
//   }
// }
//
// class _ChipToggle extends StatelessWidget {
//   final String label;
//   final bool selected;
//   final VoidCallback onTap;
//   final double radius;
//   const _ChipToggle({
//     super.key,
//     required this.label,
//     required this.selected,
//     required this.onTap,
//     required this.radius,
//   });
//
//   @override
//   Widget build(BuildContext context) => InkWell(
//     borderRadius: BorderRadius.circular(radius),
//     onTap: onTap,
//     child: Container(
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
//       decoration: BoxDecoration(
//         color: selected ? const Color(0xFFFFE5E5) : Colors.white,
//         borderRadius: BorderRadius.circular(radius),
//         border: Border.all(
//           color: selected ? const Color(0xFFE53935) : const Color(0xFFE5E7EB),
//           width: 1.5,
//         ),
//       ),
//       child: Text(
//         label,
//         style: TextStyle(
//           fontWeight: FontWeight.w700,
//           color: selected ? const Color(0xFFE53935) : Colors.black87,
//         ),
//       ),
//     ),
//   );
// }
//
// class _RowLabel extends StatelessWidget {
//   final String text;
//   const _RowLabel(this.text, {super.key});
//   @override
//   Widget build(BuildContext context) =>
//       Text(text, style: const TextStyle(fontWeight: FontWeight.w700));
// }
//
// class _StatChip extends StatelessWidget {
//   final String title;
//   final String value;
//   const _StatChip({required this.title, required this.value, super.key});
//
//   @override
//   Widget build(BuildContext context) => Container(
//     padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
//     decoration: BoxDecoration(
//       color: Colors.white,
//       borderRadius: BorderRadius.circular(12),
//       border: Border.all(color: const Color(0xFFE5E7EB)),
//       boxShadow: [
//         BoxShadow(
//           color: Colors.black.withOpacity(0.05),
//           blurRadius: 10,
//           offset: const Offset(0, 4),
//         ),
//       ],
//     ),
//     child: Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         Text(
//           title,
//           style: const TextStyle(
//             color: Color(0xFF6B7280),
//             fontWeight: FontWeight.w600,
//           ),
//         ),
//         const SizedBox(height: 2),
//         Text(
//           value,
//           style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
//         ),
//       ],
//     ),
//   );
// }
