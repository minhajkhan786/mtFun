// lib/screens/starline_odd_even_board_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/KingStarline&Jackpot/StarlineBidService.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';

import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';

enum GameType { odd, even }

class StarlineOddEvenBoardScreen extends StatefulWidget {
  final String title;
  final int gameId; // TYPE id (sent as STRING in API)
  final String gameType; // e.g. "oddEven"
  final String gameName; // label
  final bool selectionStatus; // UI only (OPEN/CLOSE badge)

  const StarlineOddEvenBoardScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameType,
    this.gameName = "",
    required this.selectionStatus,
  }) : super(key: key);

  @override
  _StarlineOddEvenBoardScreenState createState() =>
      _StarlineOddEvenBoardScreenState();
}

class _StarlineOddEvenBoardScreenState
    extends State<StarlineOddEvenBoardScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFD24A45); // brand red
  final double _radius = 22;

  GameType? _selectedGameType = GameType.odd; // default Odd
  final TextEditingController _pointsController = TextEditingController();
  final FocusNode _pointsFocus = FocusNode();

  /// Parent entries: each is one Odd/Even line with points
  /// { "points": "xx", "bidType": "Odd"|"Even" }
  final List<Map<String, String>> _entries = [];

  // services / auth
  final GetStorage storage = GetStorage();
  late final StarlineBidService _bidService;
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;

  // Wallet: mirror from GetX controller (single source of truth)
  int _walletBalance = 0;
  Worker? _walletWorker;

  bool _isApiCalling = false;

  // messages
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _msgTimer;

  String get _lockedSession => widget.selectionStatus ? 'OPEN' : 'CLOSE';

  // ---- helpers: robust wallet parsing ----
  int _parseWallet(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    final s = raw.toString();
    // remove everything except digits
    final cleaned = s.replaceAll(RegExp(r'[^\d]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _bidService = StarlineBidService(storage);

    _accessToken = storage.read('accessToken') ?? '';
    _registerId = storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;

    // Initial wallet (controller first, then storage fallback)
    _walletBalance = _parseWallet(userController.walletBalance.value);
    if (_walletBalance == 0) {
      _walletBalance = _parseWallet(storage.read('walletBalance'));
    }

    // IMPORTANT: only mirror from controller; don't listen to storage (storage can flash null/0)
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      final p = _parseWallet(val);
      if (mounted) setState(() => _walletBalance = p);
    });
  }

  @override
  void dispose() {
    _pointsController.dispose();
    _pointsFocus.dispose();
    _walletWorker?.dispose();
    _msgTimer?.cancel();
    super.dispose();
  }

  // ---------- messaging ----------
  void _showMessage(String message, {bool isError = false}) {
    _msgTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = message;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _msgTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _messageToShow = null);
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    if (_messageToShow != null) setState(() => _messageToShow = null);
  }

  // ---------- helpers ----------
  Market _detectMarket() {
    final s = ('${widget.title} ${widget.gameName}').toLowerCase();
    return s.contains('jackpot') ? Market.jackpot : Market.starline;
  }

  List<String> _digitsForType(String bidType) =>
      bidType == 'Odd' ? ['1', '3', '5', '7', '9'] : ['0', '2', '4', '6', '8'];

  /// Each map: {digit, points, bidType, parentIndex}
  List<Map<String, dynamic>> _expandedRowsForUi() {
    final out = <Map<String, dynamic>>[];
    for (int i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final pts = e['points'] ?? '0';
      final type = e['bidType'] ?? 'Odd';
      for (final d in _digitsForType(type)) {
        out.add({'digit': d, 'points': pts, 'bidType': type, 'parentIndex': i});
      }
    }
    return out;
  }

  /// Build bulk bid map for API: {digit: points} and true total
  (Map<String, String>, int) _buildBidMapAndTrueTotal() {
    final Map<String, String> out = {};
    int trueTotal = 0;
    for (final e in _entries) {
      final pts = int.tryParse(e['points'] ?? '0') ?? 0;
      if (pts <= 0) continue;
      for (final d in _digitsForType(e['bidType'] ?? 'Odd')) {
        out[d] = pts.toString();
        trueTotal += pts; // 5 digits * pts for Odd/Even
      }
    }
    return (out, trueTotal);
  }

  int _getUiTotalPoints() {
    final (_, total) = _buildBidMapAndTrueTotal();
    return total;
  }

  // ---------- add/remove ----------
  void _addEntry() {
    if (_isApiCalling) return;
    _clearMessage();

    final points = _pointsController.text.trim();
    final int? parsed = int.tryParse(points);
    if (parsed == null || parsed < 10 || parsed > 1000) {
      _showMessage('Points 10–1000 ke beech do.', isError: true);
      return;
    }

    final bidType = _selectedGameType == GameType.odd ? 'Odd' : 'Even';

    setState(() {
      // keep single row per type (replace if exists)
      _entries.removeWhere((e) => e['bidType'] == bidType);
      _entries.add({'points': points, 'bidType': bidType});
      _pointsController.clear();
      _pointsFocus.requestFocus();
    });

    _showMessage('$bidType bid added!');
  }

  void _deleteParentByIndex(int parentIndex) {
    if (_isApiCalling) return;
    _clearMessage();
    if (parentIndex < 0 || parentIndex >= _entries.length) return;
    setState(() => _entries.removeAt(parentIndex));
    _showMessage('Entry deleted.');
  }

  // ---------- confirm & submit ----------
  void _showConfirmationDialog() {
    _clearMessage();
    if (_isApiCalling) return;

    if (_entries.isEmpty) {
      _showMessage('Pehle koi entry add karo.', isError: true);
      return;
    }

    final (bidMap, trueTotal) = _buildBidMapAndTrueTotal();

    // ✅ Always refresh latest wallet from GetX before comparing
    final latest = _parseWallet(userController.walletBalance.value);
    if (latest != _walletBalance) {
      setState(() => _walletBalance = latest);
    }

    if (_walletBalance < trueTotal) {
      _showMessage('Wallet balance kam hai.', isError: true);
      return;
    }

    final rows = _expandedRowsForUi()
        .map(
          (r) => {
            'digit': r['digit'] as String,
            'pana': '',
            'points': r['points'] as String,
            'type': _lockedSession, // UI label only
            'bidType': r['bidType'] as String,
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
        totalBids: rows.length,
        totalBidsAmount: trueTotal,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - trueTotal).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isApiCalling = true);
          final ok = await _placeFinalBids(bidMap, trueTotal);
          if (!mounted) return;
          setState(() => _isApiCalling = false);
          if (ok) setState(() => _entries.clear());
        },
      ),
    );
  }

  Future<bool> _placeFinalBids(
    Map<String, String> bidMap,
    int trueTotal,
  ) async {
    if (_accessToken.isEmpty || _registerId.isEmpty) {
      if (!mounted) return false;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Authentication error. Please log in again.',
        ),
      );
      return false;
    }

    // device info from storage (fallbacks)
    final deviceId = storage.read('deviceId')?.toString() ?? 'odd_even_device';
    final deviceName =
        storage.read('deviceName')?.toString() ?? 'OddEvenBoardApp';

    try {
      final market = _detectMarket();

      // Single unified payload; only endpoint differs by market.
      final resp = await _bidService.placeFinalBids(
        market: market,
        accessToken: _accessToken,
        registerId: _registerId,
        deviceId: deviceId,
        deviceName: deviceName,
        accountStatus: _accountStatus,
        bidAmounts: bidMap, // per-digit
        gameId: widget.gameId, // TYPE id (sent as STRING)
        gameType: widget.gameType, // e.g. "oddEven"
        totalBidAmount: trueTotal,
      );

      if (resp['status'] == true) {
        // Prefer server wallet
        final dynamic updatedBalanceRaw =
            resp['updatedWalletBalance'] ??
            resp['data']?['updatedWalletBalance'] ??
            resp['data']?['wallet_balance'];
        final int newBal = _parseWallet(updatedBalanceRaw) == 0
            ? (_walletBalance - trueTotal)
            : _parseWallet(updatedBalanceRaw);

        await _bidService.updateWalletBalance(newBal);
        userController.walletBalance.value = newBal.toString();

        if (mounted) {
          setState(() => _walletBalance = newBal);
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => const BidSuccessDialog(),
          );
        }
        return true;
      } else {
        final msg = (resp['msg'] ?? 'Unknown error occurred.').toString();
        if (mounted) {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => BidFailureDialog(errorMessage: msg),
          );
        }
        return false;
      }
    } catch (_) {
      if (!mounted) return false;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'An unexpected error occurred during bid submission.',
        ),
      );
      return false;
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final expanded = _expandedRowsForUi();
    final totalBids = expanded.length;
    final uiTotal = _getUiTotalPoints();
    final canSubmit = !_isApiCalling && expanded.isNotEmpty;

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
            onTap: _isApiCalling ? null : () => Navigator.pop(context),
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
          style: TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: (widget.selectionStatus ? Colors.green : _primary)
                      .withOpacity(.08),
                  border: Border.all(
                    color: (widget.selectionStatus ? Colors.green : _primary)
                        .withOpacity(.22),
                  ),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _lockedSession,
                  style: TextStyle(
                    color: widget.selectionStatus ? Colors.green : _primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    letterSpacing: .2,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Obx(
              () => _WalletPill(
                amount: userController.walletBalance.value,
                color: _primary,
              ),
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
                        _RowLabel('Choose Type'),
                        const SizedBox(height: 10),
                        _SegmentedToggle(
                          radius: _radius,
                          primary: _primary,
                          selected: _selectedGameType,
                          onChanged: (val) =>
                              setState(() => _selectedGameType = val),
                        ),
                        const SizedBox(height: 16),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _pointsController,
                          focusNode: _pointsFocus,
                          hint: '10 – 1000',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          onTap: _clearMessage,
                          onSubmitted: () => _addEntry(),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isApiCalling ? null : _addEntry,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isApiCalling
                                  ? Colors.grey
                                  : _primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                            child: _isApiCalling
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

                // -------- Expanded Rows (Digits) --------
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
                                'Points',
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
                            Expanded(
                              child: Text(
                                'Session',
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
                        if (expanded.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No entries yet. Add some data!',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        else
                          ...expanded.asMap().entries.map((e) {
                            final i = e.key;
                            final r = e.value;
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
                                        r['digit'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        r['points'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        r['bidType'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        _lockedSession,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: Colors.red,
                                      ),
                                      tooltip: 'Remove ${r['bidType']} set',
                                      onPressed: _isApiCalling
                                          ? null
                                          : () => _deleteParentByIndex(
                                              r['parentIndex'] as int,
                                            ),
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
                    _StatChip(title: 'Points', value: '$uiTotal'),
                    const Spacer(),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: canSubmit ? _showConfirmationDialog : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: canSubmit ? _primary : Colors.grey,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(_radius),
                          ),
                        ),
                        child: _isApiCalling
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

            // Toast/Message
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
  final FocusNode? focusNode;
  final String hint;
  final double radius;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool enabled;
  final VoidCallback? onTap;
  final VoidCallback? onSubmitted;

  const _CapsuleField({
    required this.controller,
    this.focusNode,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.enabled = true,
    this.onTap,
    this.onSubmitted,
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
      focusNode: focusNode,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      cursorColor: const Color(0xFF9CA3AF),
      enabled: enabled,
      onTap: onTap,
      onSubmitted: (_) => onSubmitted?.call(),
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
      border: Border.all(color: Color(0xFFE5E7EB)),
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

class _SegmentedToggle extends StatelessWidget {
  final GameType? selected;
  final ValueChanged<GameType> onChanged;
  final double radius;
  final Color primary;

  const _SegmentedToggle({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.radius,
    required this.primary,
  });

  @override
  Widget build(BuildContext context) {
    final optStyle = (bool isActive) => BoxDecoration(
      color: isActive ? primary : Colors.white,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: isActive ? primary : const Color(0xFFE5E7EB)),
      boxShadow: isActive
          ? [
              BoxShadow(
                color: primary.withOpacity(.2),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ]
          : [],
    );

    Widget pill(String label, GameType type) {
      final active = selected == type;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: () => onChanged(type),
          child: Container(
            height: 42,
            alignment: Alignment.center,
            decoration: optStyle(active),
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.black87,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        pill('Odd', GameType.odd),
        const SizedBox(width: 10),
        pill('Even', GameType.even),
      ],
    );
  }
}
