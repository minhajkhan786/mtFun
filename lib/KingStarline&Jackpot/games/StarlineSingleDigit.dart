// lib/screens/starline_single_digit_bet_screen.dart
import 'dart:async';
import 'dart:developer';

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

/// Simple model for Starline sessions (id + human label)
class StarlineSession {
  final int id;
  final String timeLabel; // e.g., "09:30 PM"
  StarlineSession({required this.id, required this.timeLabel});
}

class StarlineSingleDigitBetScreen extends StatefulWidget {
  final String title; // e.g., "Starline Single Digit"
  final String gameCategoryType; // e.g., "singleDigits"
  final int gameId; // TYPE id (sent as STRING)
  final String gameName; // e.g., "Starline ..." / "Jackpot ..."
  final bool selectionStatus; // true => bidding open (UI)

  /// Optional Starline time-slot info (UI only; not sent to API)
  final int? starlineSessionId;
  final String? starlineSessionTimeLabel;
  final List<StarlineSession>? sessions;
  final bool autoPickSession;

  const StarlineSingleDigitBetScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
    required this.selectionStatus,
    this.starlineSessionId,
    this.starlineSessionTimeLabel,
    this.sessions,
    this.autoPickSession = true,
  });

  @override
  State<StarlineSingleDigitBetScreen> createState() =>
      _StarlineSingleDigitBetScreenState();
}

class _StarlineSingleDigitBetScreenState
    extends State<StarlineSingleDigitBetScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFD24A45); // brand red
  final double _radius = 22;

  /// Amount limits (minBid can be overridden from storage)
  static const int _defaultMinBid = 10;
  static const int _maxBet = 1000;

  // Controllers
  final TextEditingController digitController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();

  // Stable FocusNodes (fixes input focus bug)
  final FocusNode _digitFocus = FocusNode();
  final FocusNode _pointsFocus = FocusNode();

  final List<String> _digitOptions = List<String>.generate(
    10,
    (i) => '$i',
  ); // 0..9
  List<String> _filteredDigitOptions = [];
  bool _isDigitSuggestionsVisible = false;

  /// Local entries: {digit, points}
  final List<Map<String, String>> _addedEntries = [];

  late final GetStorage _storage = GetStorage();
  late final StarlineBidService _bidService;

  late String _registerId;
  bool _accountStatus = false;
  int _walletBalance = 0; // used for guards/calculation
  bool _isApiCalling = false;

  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // Keep a GetX worker to mirror wallet -> _walletBalance
  Worker? _walletWorker;

  // UI-only session label
  String? _resolvedSessionTime;

  @override
  void initState() {
    super.initState();
    _bidService = StarlineBidService(_storage);

    // Initial wallet from controller (fallback to storage once if needed)
    final num? wb = num.tryParse(userController.walletBalance.value);
    _walletBalance =
        wb?.toInt() ??
        int.tryParse((_storage.read('walletBalance') ?? '').toString()) ??
        0;

    // Reactively mirror controller's wallet into local int (single source of truth)
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      final p = int.tryParse(val) ?? 0;
      if (mounted) setState(() => _walletBalance = p);
    });

    _loadInitialData();
    digitController.addListener(_onDigitChanged);
    _resolveSessionLabelForUi();
  }

  @override
  void dispose() {
    digitController.removeListener(_onDigitChanged);
    digitController.dispose();
    pointsController.dispose();

    _digitFocus.dispose();
    _pointsFocus.dispose();

    _walletWorker?.dispose();
    _messageDismissTimer?.cancel();
    super.dispose();
  }

  void _resolveSessionLabelForUi() {
    _resolvedSessionTime = widget.starlineSessionTimeLabel;
    if (_resolvedSessionTime == null &&
        (widget.sessions?.isNotEmpty ?? false) &&
        widget.autoPickSession) {
      final now = DateTime.now();
      final fmt = DateFormat('hh:mm a');
      for (final s in widget.sessions!) {
        try {
          final t = fmt.parse(s.timeLabel);
          final candidate = DateTime(
            now.year,
            now.month,
            now.day,
            t.hour,
            t.minute,
          );
          if (!candidate.isBefore(now)) {
            _resolvedSessionTime = s.timeLabel;
            break;
          }
        } catch (_) {}
      }
    }
  }

  Future<void> _loadInitialData() async {
    _registerId = _storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;

    // IMPORTANT: Do NOT listen to storage for wallet (it can emit null/0 during boot).
    // We mirror from controller via _walletWorker instead.
  }

  // -------- helpers --------
  Market _detectMarket() {
    final s = ('${widget.title} ${widget.gameName}').toLowerCase();
    return s.contains('jackpot') ? Market.jackpot : Market.starline;
  }

  bool get _biddingClosed => !widget.selectionStatus;

  void _onDigitChanged() {
    final text = digitController.text;
    if (text.isEmpty) {
      setState(() {
        _filteredDigitOptions = [];
        _isDigitSuggestionsVisible = false;
      });
      return;
    }
    setState(() {
      _filteredDigitOptions = _digitOptions
          .where((o) => o.startsWith(text))
          .toList();
      _isDigitSuggestionsVisible = _filteredDigitOptions.isNotEmpty;
    });
  }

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

  int _getTotalPoints() => _addedEntries.fold<int>(
    0,
    (sum, e) => sum + (int.tryParse(e['points'] ?? '0') ?? 0),
  );

  // -------- add/remove --------
  void _addEntry() {
    _clearMessage();
    if (_isApiCalling) return;

    if (_biddingClosed) {
      _showMessage('Bidding is closed for this slot.', isError: true);
      return;
    }

    final digit = digitController.text.trim();
    final pointsStr = pointsController.text.trim();

    if (digit.isEmpty || digit.length != 1 || !_digitOptions.contains(digit)) {
      _showMessage('Please enter a valid single digit (0-9).', isError: true);
      return;
    }
    if (pointsStr.isEmpty) {
      _showMessage('Please enter an amount.', isError: true);
      return;
    }

    final fromStorage =
        int.tryParse(_storage.read('minBid')?.toString() ?? '') ??
        _defaultMinBid;
    final minBid = fromStorage > 0 ? fromStorage : _defaultMinBid;

    final points = int.tryParse(pointsStr);
    if (points == null) {
      _showMessage('Amount must be a number.', isError: true);
      return;
    }
    if (points < minBid || points > _maxBet) {
      _showMessage(
        'Amount must be between $minBid and $_maxBet.',
        isError: true,
      );
      return;
    }

    // Calculate total after replacing/adding this entry
    int currentTotal = _getTotalPoints();
    final idx = _addedEntries.indexWhere((e) => e['digit'] == digit);
    if (idx != -1) {
      currentTotal -= (int.tryParse(_addedEntries[idx]['points'] ?? '0') ?? 0);
    }
    final totalWithNew = currentTotal + points;
    if (totalWithNew > _walletBalance) {
      _showMessage(
        'Insufficient wallet balance to place these bids.',
        isError: true,
      );
      return;
    }

    setState(() {
      if (idx != -1) {
        _addedEntries[idx]['points'] = points.toString();
        _showMessage('Updated digit $digit amount to $points.');
      } else {
        _addedEntries.add({'digit': digit, 'points': points.toString()});
        _showMessage('Added bid: Digit $digit, Amount $points.');
      }
      digitController.clear();
      pointsController.clear();
      _isDigitSuggestionsVisible = false;

      _digitFocus.requestFocus();
    });
  }

  void _removeEntry(int index) {
    _clearMessage();
    if (_isApiCalling) return;
    setState(() {
      final removed = _addedEntries[index];
      _addedEntries.removeAt(index);
      _showMessage('Removed bid: Digit ${removed['digit']}.');
    });
  }

  // -------- confirm & submit --------
  void _showConfirmationDialog() {
    FocusScope.of(context).unfocus();
    _clearMessage();
    if (_isApiCalling) return;

    if (_addedEntries.isEmpty) {
      _showMessage(
        'Please add at least one bid before submitting.',
        isError: true,
      );
      return;
    }
    if (_biddingClosed) {
      _showMessage('Bidding is closed for this slot.', isError: true);
      return;
    }

    final totalPointsForConfirmation = _getTotalPoints();
    if (totalPointsForConfirmation > _walletBalance) {
      _showMessage('Insufficient wallet balance to submit.', isError: true);
      return;
    }

    final bidsForConfirmation = _addedEntries
        .map((e) => {'digit': e['digit']!, 'points': e['points']!})
        .toList();

    final formattedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => BidConfirmationDialog(
        gameTitle: widget.title,
        gameDate: formattedDate,
        bids: bidsForConfirmation,
        totalBids: bidsForConfirmation.length,
        totalBidsAmount: totalPointsForConfirmation,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction:
            (_walletBalance - totalPointsForConfirmation).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          await _placeFinalBids();
        },
      ),
    );
  }

  Future<void> _placeFinalBids() async {
    if (!mounted) return;

    setState(() => _isApiCalling = true);
    _clearMessage();
    FocusScope.of(context).unfocus();

    if (_addedEntries.isEmpty) {
      _showMessage('No bids to submit.', isError: true);
      if (mounted) setState(() => _isApiCalling = false);
      return;
    }

    final accessToken = _storage.read('accessToken') as String?;
    final deviceId = _storage.read('deviceId') as String?;
    final deviceName = _storage.read('deviceName') as String?;
    if (accessToken == null || deviceId == null || deviceName == null) {
      _showMessage('Authentication error. Please log in again.', isError: true);
      if (mounted) setState(() => _isApiCalling = false);
      return;
    }

    // Build (digit -> amount) map
    final bidAmounts = <String, String>{};
    var totalBidAmount = 0;
    for (final bid in _addedEntries) {
      final d = bid['digit'];
      final p = int.tryParse(bid['points'] ?? '0') ?? 0;
      if (d != null && p > 0) {
        bidAmounts[d] = p.toString();
        totalBidAmount += p;
      }
    }

    try {
      final market = _detectMarket();

      final resp = await _bidService.placeFinalBids(
        market: market,
        accessToken: accessToken,
        registerId: _registerId,
        deviceId: deviceId,
        deviceName: deviceName,
        accountStatus: _accountStatus,
        bidAmounts: bidAmounts,
        gameId: widget.gameId,
        gameType: widget.gameCategoryType,
        totalBidAmount: totalBidAmount,
      );

      if (!mounted) return;

      if (resp['status'] == true) {
        final dynamic serverBal =
            resp['updatedWalletBalance'] ??
            resp['data']?['updatedWalletBalance'] ??
            resp['data']?['wallet_balance'];

        final int newBalance =
            int.tryParse(serverBal?.toString() ?? '') ??
            (_walletBalance - totalBidAmount);

        // Update storage and controller (controller drives UI via worker)
        await _storage.write('walletBalance', newBalance);
        userController.walletBalance.value = newBalance.toString();

        setState(() {
          _addedEntries.clear();
          digitController.clear();
          pointsController.clear();
          _isDigitSuggestionsVisible = false;
        });

        _showMessage('All bids submitted successfully!');
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );
      } else {
        final err = (resp['msg'] as String?) ?? 'Unknown error occurred.';
        _showMessage(err, isError: true);
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: err),
        );
      }
    } catch (e) {
      log('Bid submission error: $e');
      final msg = 'An unexpected error occurred: $e';
      _showMessage(msg, isError: true);
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => BidFailureDialog(errorMessage: msg),
      );
    } finally {
      if (mounted) setState(() => _isApiCalling = false);
    }
  }

  // -------- UI --------
  @override
  Widget build(BuildContext context) {
    final totalBids = _addedEntries.length;
    final totalPoints = _getTotalPoints();
    final canSubmit = !_isApiCalling && _addedEntries.isNotEmpty;
    final isStarline = widget.gameName.toLowerCase().contains('starline');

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
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (isStarline && _resolvedSessionTime != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _primary.withOpacity(.08),
                    border: Border.all(color: _primary.withOpacity(.22)),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _resolvedSessionTime!,
                    style: TextStyle(
                      color: _primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      letterSpacing: .2,
                    ),
                  ),
                ),
              ),
            ),

          // Show wallet using controller (source of truth)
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
                        _RowLabel('Enter Single Digit'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: digitController,
                          focusNode: _digitFocus,
                          hint: '0–9',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(1),
                          ],
                          enabled: !_isApiCalling && !_biddingClosed,
                          onTap: _clearMessage,
                          onSubmitted: () => _pointsFocus.requestFocus(),
                        ),

                        // Inline suggestions list (styled)
                        if (_isDigitSuggestionsVisible)
                          Container(
                            margin: const EdgeInsets.only(top: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _border),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.06),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              itemCount: _filteredDigitOptions.length,
                              itemBuilder: (_, i) {
                                final opt = _filteredDigitOptions[i];
                                return ListTile(
                                  dense: true,
                                  title: Text(opt),
                                  onTap: () {
                                    setState(() {
                                      digitController.text = opt;
                                      _isDigitSuggestionsVisible = false;
                                    });
                                    _pointsFocus.requestFocus();
                                  },
                                );
                              },
                            ),
                          ),

                        const SizedBox(height: 14),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: pointsController,
                          focusNode: _pointsFocus,
                          hint: 'Enter amount',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          enabled: !_isApiCalling && !_biddingClosed,
                          onTap: _clearMessage,
                          onSubmitted: () => _addEntry(),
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
                              backgroundColor: (_isApiCalling || _biddingClosed)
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
                                    "ADD BID",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),

                        if (_biddingClosed) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _primary.withOpacity(.06),
                              border: Border.all(
                                color: _primary.withOpacity(.18),
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.lock_clock_rounded, color: _primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Bidding is closed for this slot.',
                                    style: TextStyle(
                                      color: Colors.black87,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
                            const SizedBox(width: 36),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_addedEntries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No bids yet. Add some data!',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        else
                          ..._addedEntries.asMap().entries.map((e) {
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
                    _StatChip(title: 'Bids', value: '$totalBids'),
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
