import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';

import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';
import '../StarlineBidService.dart';

class StarlineTPMotorsScreen extends StatefulWidget {
  final String title;
  final String gameCategoryType; // e.g. "triplePana"
  final int gameId; // STARLINE session/slot id
  final String gameName; // human label like "12:30 PM"
  final bool selectionStatus; // true=open, false=closed

  const StarlineTPMotorsScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
    required this.selectionStatus,
  });

  @override
  State<StarlineTPMotorsScreen> createState() => _StarlineTPMotorsScreenState();
}

class _StarlineTPMotorsScreenState extends State<StarlineTPMotorsScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFD24A45);
  final double _radius = 22;

  // UI/session label only (Starline API ignores this) — Always OPEN
  static const String selectedGameBetType = "OPEN";
  bool get _biddingClosed => !widget.selectionStatus;

  final TextEditingController digitController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();
  final FocusNode _digitFocus = FocusNode();
  final FocusNode _pointsFocus = FocusNode();

  final List<String> triplePanaOptions = const [
    "000",
    "111",
    "222",
    "333",
    "444",
    "555",
    "666",
    "777",
    "888",
    "999",
  ];

  // Local list: {digit, amount, type, gameType}
  final List<Map<String, String>> addedEntries = [];

  // services / auth
  late final GetStorage storage;
  late final StarlineBidService _bidService;

  String accessToken = '';
  String registerId = '';
  bool accountStatus = false;
  int walletBalance = 0;
  int minBid = 10;
  static const int _maxBid = 1000;

  // device headers (from storage with fallbacks)
  String get _deviceId =>
      storage.read('deviceId')?.toString() ?? 'flutter_device';
  String get _deviceName =>
      storage.read('deviceName')?.toString() ?? 'Flutter_App';

  // messages
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  bool _isApiCalling = false;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());
  Worker? _walletWorker;

  int _parseWallet(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    storage = GetStorage();
    _bidService = StarlineBidService(storage);
    _loadInitialData();

    // initial wallet from controller -> fallback to storage
    walletBalance = _parseWallet(userController.walletBalance.value);
    if (walletBalance == 0) {
      walletBalance = _parseWallet(storage.read('walletBalance'));
    }
    // live wallet sync from controller (avoids 0-flash)
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      if (!mounted) return;
      setState(() => walletBalance = _parseWallet(val));
    });

    digitController.addListener(() {}); // kept for symmetry (no-op)
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    minBid = int.tryParse(storage.read('minBid')?.toString() ?? '10') ?? 10;

    // Just log basics
    log(
      'TPMotors init: token=${accessToken.isNotEmpty}, reg=${registerId.isNotEmpty}, acc=$accountStatus, minBid=$minBid',
    );
  }

  @override
  void dispose() {
    digitController.dispose();
    pointsController.dispose();
    _digitFocus.dispose();
    _pointsFocus.dispose();
    _messageDismissTimer?.cancel();
    _walletWorker?.dispose();
    super.dispose();
  }

  // ---------- messages ----------
  void _showMessage(String message, {bool isError = false}) {
    _messageDismissTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = message;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _messageDismissTimer = Timer(const Duration(seconds: 3), _clearMessage);
  }

  void _clearMessage() {
    if (!mounted) return;
    setState(() => _messageToShow = null);
    _messageDismissTimer?.cancel();
  }

  // ---------- add/remove ----------
  void _addEntry() {
    _clearMessage();
    if (_isApiCalling) return;

    if (_biddingClosed) {
      _showMessage('Bidding is closed for this slot.', isError: true);
      return;
    }

    final digit = digitController.text.trim();
    final pointsStr = pointsController.text.trim();

    if (digit.length != 3 || int.tryParse(digit) == null) {
      _showMessage(
        'Enter a valid Triple Panna (3-digit) number.',
        isError: true,
      );
      return;
    }
    if (!triplePanaOptions.contains(digit)) {
      _showMessage('Invalid Triple Panna number.', isError: true);
      return;
    }
    final pts = int.tryParse(pointsStr);
    if (pts == null || pts < minBid || pts > _maxBid) {
      _showMessage(
        'Points must be between $minBid and $_maxBid.',
        isError: true,
      );
      return;
    }

    // wallet guard (replace if exists)
    int currentTotal = _getTotalPoints();
    final idx = addedEntries.indexWhere(
      (e) => e['digit'] == digit && e['type'] == selectedGameBetType,
    );
    if (idx != -1) {
      currentTotal -= int.tryParse(addedEntries[idx]['amount'] ?? '0') ?? 0;
    }
    if (currentTotal + pts > walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    setState(() {
      if (idx != -1) {
        addedEntries[idx]['amount'] = pts.toString(); // replace
        _showMessage('Updated bid for $digit.');
      } else {
        addedEntries.add({
          "digit": digit,
          "amount": pts.toString(),
          "type": selectedGameBetType, // "OPEN" — UI only
          "gameType": widget.gameCategoryType, // "triplePana"
        });
        _showMessage("Added bid: $digit - $pts points");
      }
      digitController.clear();
      pointsController.clear();
      _pointsFocus.requestFocus();
    });
  }

  void _removeEntry(int index) {
    _clearMessage();
    if (_isApiCalling || index < 0 || index >= addedEntries.length) return;

    setState(() {
      final removed = addedEntries[index];
      addedEntries.removeAt(index);
      _showMessage("Removed bid: ${removed['digit']}");
    });
  }

  int _getTotalPoints() {
    return addedEntries.fold(
      0,
      (sum, item) => sum + (int.tryParse(item['amount'] ?? '0') ?? 0),
    );
  }

  // ---------- confirm & submit ----------
  void _showConfirmationDialog() {
    _clearMessage();

    final int totalPoints = _getTotalPoints();
    if (_biddingClosed) {
      _showMessage("Bidding is closed for this slot.", isError: true);
      return;
    }
    if (totalPoints == 0) {
      _showMessage("No bids added to submit.", isError: true);
      return;
    }
    // sync latest before final check
    final latest = _parseWallet(userController.walletBalance.value);
    if (latest != walletBalance) setState(() => walletBalance = latest);

    if (walletBalance < totalPoints) {
      _showMessage("Insufficient wallet balance.", isError: true);
      return;
    }

    final formattedDate = DateFormat(
      'dd MMM yyyy, hh:mm a',
    ).format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => BidConfirmationDialog(
        gameTitle: widget.title,
        gameDate: formattedDate,
        bids: addedEntries.map((bid) {
          return {
            "digit": bid['digit']!,
            "points": bid['amount']!,
            "type": bid['type']!, // "OPEN"
            "pana": bid['digit']!,
            "jodi": "",
          };
        }).toList(),
        totalBids: addedEntries.length,
        totalBidsAmount: totalPoints,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - totalPoints).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          setState(() => _isApiCalling = true);
          final ok = await _placeFinalBids();
          if (mounted) setState(() => _isApiCalling = false);
          if (ok && mounted) setState(() => addedEntries.clear());
        },
      ),
    );
  }

  Future<bool> _placeFinalBids() async {
    final Map<String, String> bidPayload = {};
    int total = 0;
    for (final e in addedEntries) {
      final d = e['digit'] ?? '';
      final a = int.tryParse(e['amount'] ?? '0') ?? 0;
      if (d.isNotEmpty && a > 0) {
        bidPayload[d] = a.toString();
        total += a;
      }
    }

    if (bidPayload.isEmpty) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            const BidFailureDialog(errorMessage: 'No valid bids to submit.'),
      );
      return false;
    }

    if (accessToken.isEmpty || registerId.isEmpty) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Authentication error. Please log in again.',
        ),
      );
      return false;
    }

    try {
      final result = await _bidService.placeFinalBids(
        market: Market.starline,
        accessToken: accessToken,
        registerId: registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: accountStatus,
        bidAmounts: bidPayload,
        gameType: widget.gameCategoryType, // "triplePana"
        gameId: widget.gameId,
        totalBidAmount: total,
      );

      if (!mounted) return false;

      if (result['status'] == true) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );

        // Prefer server wallet if available
        final data = result['data'] as Map<String, dynamic>?;
        final serverRaw =
            data?['updatedWalletBalance'] ?? data?['wallet_balance'];
        final int newBal = _parseWallet(serverRaw) == 0
            ? (walletBalance - total)
            : _parseWallet(serverRaw);

        await _bidService.updateWalletBalance(newBal);
        userController.walletBalance.value = newBal.toString();
        if (mounted) setState(() => walletBalance = newBal);

        return true;
      } else {
        final msg = (result['msg'] ?? 'Something went wrong').toString();
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: msg),
        );
        return false;
      }
    } catch (e) {
      log('TPMotors placeFinalBids error: $e', name: 'StarlineTPMotorsScreen');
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
    final totalPoints = _getTotalPoints();
    final canSubmit = !_isApiCalling && !_biddingClosed && totalPoints > 0;

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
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
            style: const TextStyle(
              color: Colors.black,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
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
                  if (_biddingClosed)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade200),
                      ),
                      child: Row(
                        children: const [
                          Icon(
                            Icons.lock_clock,
                            size: 18,
                            color: Colors.black87,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Bidding is closed for this slot.',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // -------- Input Card --------
                  _Card(
                    radius: _radius,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _RowLabel('Triple Panna'),
                          const SizedBox(height: 8),
                          _CapsuleAutocomplete(
                            controller: digitController,
                            focusNode: _digitFocus,
                            hint: 'e.g., 777',
                            radius: _radius,
                            options: triplePanaOptions,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onTap: _clearMessage,
                            onSelected: (_) => _pointsFocus.requestFocus(),
                            onSubmitted: () => _pointsFocus.requestFocus(),
                            enabled: !_isApiCalling && !_biddingClosed,
                          ),

                          const SizedBox(height: 14),
                          const _RowLabel('Enter Points'),
                          const SizedBox(height: 8),
                          _CapsuleField(
                            controller: pointsController,
                            focusNode: _pointsFocus,
                            hint: '$minBid – $_maxBid',
                            radius: _radius,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            onTap: _clearMessage,
                            onSubmitted: () => _addEntry(),
                            enabled: !_isApiCalling && !_biddingClosed,
                          ),

                          const SizedBox(height: 16),
                          SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: (_isApiCalling || _biddingClosed)
                                  ? null
                                  : _addEntry,
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    (_isApiCalling || _biddingClosed)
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

                  // -------- Bids List --------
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
                              const SizedBox(width: 36),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (addedEntries.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No bids yet. Add some data!',
                                style: TextStyle(color: _muted),
                              ),
                            )
                          else
                            ...addedEntries.asMap().entries.map((e) {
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
                                          b['amount'] ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          b['type'] ?? '',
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
                                        onPressed: _isApiCalling
                                            ? null
                                            : () => _removeEntry(i),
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
                      _StatChip(title: 'Bids', value: '${addedEntries.length}'),
                      const SizedBox(width: 10),
                      _StatChip(title: 'Points', value: '$totalPoints'),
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

class _CapsuleAutocomplete extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final double radius;
  final String hint;
  final List<String> options;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSelected;
  final VoidCallback? onSubmitted;
  final bool enabled;

  const _CapsuleAutocomplete({
    required this.controller,
    this.focusNode,
    required this.radius,
    required this.hint,
    required this.options,
    this.keyboardType,
    this.inputFormatters,
    this.onTap,
    this.onSelected,
    this.onSubmitted,
    this.enabled = true,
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

    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: focusNode ?? FocusNode(),
      optionsBuilder: (text) {
        final t = text.text.trim();
        if (t.isEmpty) return const Iterable<String>.empty();
        return options.where((o) => o.startsWith(t));
      },
      onSelected: (val) {
        controller.text = val;
        onSelected?.call(val);
      },
      fieldViewBuilder: (_, c, node, onFieldSubmitted) => TextField(
        controller: c,
        focusNode: node,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        cursorColor: const Color(0xFF9CA3AF),
        onTap: onTap,
        enabled: enabled,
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
      ),
      optionsViewBuilder: (context, onSel, iterable) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220, minWidth: 160),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: iterable.length,
              itemBuilder: (_, i) {
                final opt = iterable.elementAt(i);
                return ListTile(
                  dense: true,
                  title: Text(opt),
                  onTap: () => onSel(opt),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
