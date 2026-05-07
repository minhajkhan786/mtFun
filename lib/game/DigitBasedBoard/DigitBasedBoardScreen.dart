import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../BidsServicesBulk.dart';
import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';
import '../../ulits/Constents.dart';

class DigitBasedBoardScreen extends StatefulWidget {
  final String title;
  final String gameType; // e.g. "digitBasedJodi"
  final String gameId; // parsed to int
  final String gameName; // (display only)

  const DigitBasedBoardScreen({
    Key? key,
    required this.title,
    required this.gameType,
    required this.gameId,
    required this.gameName,
  }) : super(key: key);

  @override
  State<DigitBasedBoardScreen> createState() => _DigitBasedBoardScreenState();
}

class _DigitBasedBoardScreenState extends State<DigitBasedBoardScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // Inputs
  final TextEditingController _leftDigitController = TextEditingController();
  final TextEditingController _rightDigitController = TextEditingController();
  final TextEditingController _pointsController = TextEditingController();

  // Data
  final List<Map<String, String>> _entries =
      []; // {'digit': 'xy', 'points': 'nn'}

  // Services / auth
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());
  final GetStorage _storage = GetStorage();
  late final BidServiceBulk _bidService;

  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;
  late int _walletBalance;

  // Loading flags
  bool _isAdding = false;
  bool _isSubmitting = false;

  // Message bar
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  @override
  void initState() {
    super.initState();
    _bidService = BidServiceBulk(_storage);

    _accessToken = _storage.read('accessToken')?.toString() ?? '';
    _registerId = _storage.read('registerId')?.toString() ?? '';
    _accountStatus = userController.accountStatus.value;

    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;
  }

  @override
  void dispose() {
    _leftDigitController.dispose();
    _rightDigitController.dispose();
    _pointsController.dispose();
    _messageDismissTimer?.cancel();
    super.dispose();
  }

  // ---------------- Message bar ----------------
  void _showMessage(String msg, {bool isError = false}) {
    _messageDismissTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = msg;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _messageDismissTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _messageToShow = null);
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    setState(() => _messageToShow = null);
  }

  // ---------------- Helpers ----------------
  int _getTotalPoints() =>
      _entries.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));

  void _mergeOrAdd(String digit, int amount) {
    final idx = _entries.indexWhere((e) => e['digit'] == digit);
    if (idx >= 0) {
      final cur = int.tryParse(_entries[idx]['points'] ?? '0') ?? 0;
      _entries[idx]['points'] = (cur + amount).toString();
    } else {
      _entries.add({'digit': digit, 'points': amount.toString()});
    }
  }

  // ---------------- Add flow (expand via API) ----------------
  Future<void> _addEntry() async {
    _clearMessage();
    if (_isAdding || _isSubmitting) return;

    final leftTxt = _leftDigitController.text.trim();
    final rightTxt = _rightDigitController.text.trim();
    final ptsTxt = _pointsController.text.trim();

    if (leftTxt.isEmpty && rightTxt.isEmpty) {
      _showMessage(
        'Please enter at least one digit (Left or Right).',
        isError: true,
      );
      return;
    }

    final int? pts = int.tryParse(ptsTxt);
    if (pts == null || pts < 10 || pts > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }

    if (leftTxt.isNotEmpty &&
        (leftTxt.length != 1 || int.tryParse(leftTxt) == null)) {
      _showMessage('Left digit must be a single number (0–9).', isError: true);
      return;
    }
    if (rightTxt.isNotEmpty &&
        (rightTxt.length != 1 || int.tryParse(rightTxt) == null)) {
      _showMessage('Right digit must be a single number (0–9).', isError: true);
      return;
    }

    if (_accessToken.isEmpty || _registerId.isEmpty) {
      _showMessage('Auth issue — please login again.', isError: true);
      return;
    }

    final Map<String, dynamic> body;
    if (leftTxt.isNotEmpty && rightTxt.isEmpty) {
      body = {"leftDigit": int.parse(leftTxt), "amount": pts};
    } else if (leftTxt.isEmpty && rightTxt.isNotEmpty) {
      body = {"rightDigit": int.parse(rightTxt), "amount": pts};
    } else {
      body = {
        "leftDigit": int.parse(leftTxt),
        "rightDigit": int.parse(rightTxt),
        "amount": pts,
      };
    }

    final headers = {
      'deviceId': _storage.read('deviceId')?.toString() ?? 'device_digit_based',
      'deviceName':
          _storage.read('deviceName')?.toString() ?? 'DigitBasedBoard',
      'accessStatus': _accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_accessToken',
    };

    setState(() => _isAdding = true);

    try {
      final resp = await http.post(
        Uri.parse('${Constant.apiEndpoint}digit-based-jodi'),
        headers: headers,
        body: jsonEncode(body),
      );

      final Map<String, dynamic> data = json.decode(resp.body);
      log('[DigitBased] expand HTTP ${resp.statusCode}');
      log('[DigitBased] expand resp: $data');

      if (resp.statusCode == 200 && data['status'] == true) {
        final List<dynamic> info = data['info'] ?? [];
        if (info.isEmpty) {
          _showMessage(
            'No panna/jodi received from the server.',
            isError: true,
          );
          return;
        }

        // tentative list for wallet check
        final temp = List<Map<String, String>>.from(_entries);
        for (final item in info) {
          final d = item['pana']?.toString() ?? '';
          final a = int.tryParse(item['amount']?.toString() ?? '0') ?? 0;
          if (d.isNotEmpty && a > 0) {
            final idx = temp.indexWhere((e) => e['digit'] == d);
            if (idx >= 0) {
              final cur = int.tryParse(temp[idx]['points'] ?? '0') ?? 0;
              temp[idx]['points'] = (cur + a).toString();
            } else {
              temp.add({'digit': d, 'points': a.toString()});
            }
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
          return;
        }

        setState(() {
          for (final item in info) {
            final d = item['pana']?.toString() ?? '';
            final a = int.tryParse(item['amount']?.toString() ?? '0') ?? 0;
            if (d.isNotEmpty && a > 0) {
              _mergeOrAdd(d, a);
            }
          }
          _leftDigitController.clear();
          _rightDigitController.clear();
          _pointsController.clear();
        });

        _showMessage('Pairs/Panna added successfully.', isError: false);
      } else {
        _showMessage(
          data['msg']?.toString() ?? 'Expand failed.',
          isError: true,
        );
      }
    } catch (e) {
      log('expand error: $e');
      _showMessage('Network error. Please try again later.', isError: true);
    } finally {
      if (mounted) setState(() => _isAdding = false);
    }
  }

  void _deleteEntry(int index) {
    if (_isSubmitting) return;
    setState(() {
      final removed = _entries.removeAt(index);
      _showMessage('Removed ${removed['digit']}.');
    });
  }

  // ---------------- Submit flow ----------------
  void _openConfirmDialog() {
    _clearMessage();
    if (_isSubmitting || _isAdding) return;

    if (_entries.isEmpty) {
      _showMessage('Please add at least one bid first.', isError: true);
      return;
    }

    final total = _getTotalPoints();
    if (total > _walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final bidsForDialog = _entries
        .map(
          (e) => {
            'digit': e['digit']!,
            'points': e['points']!,
            'type': 'Digit Based',
            'pana': e['digit']!,
          },
        )
        .toList();

    final whenStr = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.title,
        gameDate: whenStr,
        bids: bidsForDialog,
        totalBids: bidsForDialog.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameId: widget.gameId,
        gameType: widget.gameType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isSubmitting = true);
          final ok = await _submitBids(total);
          if (mounted) setState(() => _isSubmitting = false);
          if (ok) {
            setState(() => _entries.clear());
          }
        },
      ),
    );
  }

  Future<bool> _submitBids(int totalPoints) async {
    if (_accessToken.isEmpty || _registerId.isEmpty) {
      _showMessage('Auth issue — please login again.', isError: true);
      return false;
    }

    final int gameIdInt = int.tryParse(widget.gameId) ?? 0;

    final headers = {
      'deviceId': _storage.read('deviceId')?.toString() ?? 'device_digit_based',
      'deviceName':
          _storage.read('deviceName')?.toString() ?? 'DigitBasedBoard',
      'accessStatus': _accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_accessToken',
    };

    final payload = {
      "registerId": _registerId,
      "gameId": gameIdInt,
      "bidAmount": totalPoints,
      "gameType": widget.gameType, // "digitBasedJodi"
      "bid": _entries
          .map(
            (e) => {
              "sessionType": widget.gameType,
              "digit": e['digit'],
              "pana": e['digit'],
              "bidAmount": int.tryParse(e['points'] ?? '0') ?? 0,
            },
          )
          .toList(),
    };

    log('[DigitBased] place-bid headers: $headers');
    log('[DigitBased] place-bid body: $payload');

    try {
      final resp = await http.post(
        Uri.parse('${Constant.apiEndpoint}place-bid'),
        headers: headers,
        body: jsonEncode(payload),
      );

      final Map<String, dynamic> data = json.decode(resp.body);
      log('[DigitBased] place-bid HTTP ${resp.statusCode}');
      log('[DigitBased] place-bid resp: $data');

      if (resp.statusCode == 200 &&
          (data['status'] == true || data['status'] == 'true')) {
        final dynamic serverBal = data['updatedWalletBalance'];
        final int newBal =
            int.tryParse(serverBal?.toString() ?? '') ??
            (_walletBalance - totalPoints);

        await _bidService.updateWalletBalance(newBal);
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
      log('place-bid error: $e');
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
    final totalBids = _entries.length;
    final totalPoints = _getTotalPoints();
    final isBusy = _isAdding || _isSubmitting;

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
          widget.title,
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
                        _RowLabel('Left & Right Digit'),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _CapsuleField(
                                controller: _leftDigitController,
                                hint: 'Left (0-9)',
                                radius: _radius,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(1),
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                enabled: !isBusy,
                                onTap: _clearMessage,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _CapsuleField(
                                controller: _rightDigitController,
                                hint: 'Right (0-9)',
                                radius: _radius,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(1),
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                enabled: !isBusy,
                                onTap: _clearMessage,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _pointsController,
                          hint: 'Enter Points',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          enabled: !isBusy,
                          onTap: _clearMessage,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isBusy ? null : _addEntry,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isBusy ? Colors.grey : _primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                            child: _isAdding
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
                                    "ADD",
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
                                'Digits',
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
                        if (_entries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No entries yet. Add some data!',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        else
                          ..._entries.asMap().entries.map((e) {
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
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        color: _primary,
                                      ),
                                      onPressed: isBusy
                                          ? null
                                          : () => _deleteEntry(i),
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
            if (_entries.isNotEmpty)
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
                      _StatChip(title: 'Points', value: '$totalPoints'),
                      const Spacer(),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: (isBusy || _entries.isEmpty)
                              ? null
                              : _openConfirmDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: (isBusy || _entries.isEmpty)
                                ? Colors.grey
                                : _primary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(_radius),
                            ),
                          ),
                          child: _isSubmitting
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
