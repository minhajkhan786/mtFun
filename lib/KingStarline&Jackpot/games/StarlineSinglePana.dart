// lib/screens/starline/starline_single_panna_screen.dart
import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/KingStarline&Jackpot/StarlineBidService.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';

import '../../../components/AnimatedMessageBar.dart';
import '../../../components/BidConfirmationDialog.dart';
import '../../../components/BidFailureDialog.dart';
import '../../../components/BidSuccessDialog.dart';
import '../../Helper/UserController.dart';

// ---- Single Panna master list ----
const List<String> Single_Pana = [
  "120",
  "123",
  "124",
  "125",
  "126",
  "127",
  "128",
  "129",
  "130",
  "134",
  "135",
  "136",
  "137",
  "138",
  "139",
  "140",
  "145",
  "146",
  "147",
  "148",
  "149",
  "150",
  "156",
  "157",
  "158",
  "159",
  "160",
  "167",
  "168",
  "169",
  "170",
  "178",
  "179",
  "180",
  "189",
  "190",
  "230",
  "234",
  "235",
  "236",
  "237",
  "238",
  "239",
  "240",
  "245",
  "246",
  "247",
  "248",
  "249",
  "250",
  "256",
  "257",
  "258",
  "259",
  "260",
  "267",
  "268",
  "269",
  "270",
  "278",
  "279",
  "280",
  "289",
  "290",
  "340",
  "345",
  "346",
  "347",
  "348",
  "349",
  "350",
  "356",
  "357",
  "358",
  "359",
  "360",
  "367",
  "368",
  "369",
  "370",
  "378",
  "379",
  "380",
  "389",
  "390",
  "450",
  "456",
  "457",
  "458",
  "459",
  "460",
  "467",
  "468",
  "469",
  "470",
  "478",
  "479",
  "480",
  "489",
  "490",
  "560",
  "567",
  "568",
  "569",
  "570",
  "578",
  "579",
  "580",
  "589",
  "590",
  "670",
  "678",
  "679",
  "680",
  "689",
  "690",
  "780",
  "789",
  "790",
  "890",
];

class StarlineSinglePannaScreen extends StatefulWidget {
  final String title; // e.g. "Starline Single Panna"
  final int gameId; // TYPE id (send as STRING in API)
  final String gameType; // e.g. "singlePana"
  final String gameName; // label
  final bool selectionStatus; // true => bidding open (UI only)

  const StarlineSinglePannaScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameType,
    this.gameName = "",
    required this.selectionStatus,
  }) : super(key: key);

  @override
  State<StarlineSinglePannaScreen> createState() =>
      _StarlineSinglePannaScreenState();
}

class _StarlineSinglePannaScreenState extends State<StarlineSinglePannaScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFD24A45); // brand red
  final double _radius = 22;

  final TextEditingController digitController = TextEditingController();
  final TextEditingController amountController = TextEditingController();
  final FocusNode _digitFocus = FocusNode();
  final FocusNode _amountFocus = FocusNode();

  // UI label only (API does not use sessionType)
  final String selectedGameType = 'OPEN';

  // auth / device
  final GetStorage _box = GetStorage();
  late String accessToken;
  late String registerId;
  String deviceId = "flutter_device";
  String deviceName = "Flutter_App";
  bool accountStatus = false;

  // app state
  List<Map<String, String>> bids = []; // {digit, amount, type}
  int walletBalance = 0;
  Worker? _walletWorker;

  // message bar
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _hideTimer;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  static const int _minBet = 10;
  static const int _maxBet = 1000;

  bool get _biddingClosed => !widget.selectionStatus;

  // ---- wallet sanitize ----
  int _parseWallet(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    final cleaned = raw.toString().replaceAll(RegExp(r'[^\d]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    accessToken = _box.read('accessToken') ?? '';
    registerId = _box.read('registerId') ?? '';
    deviceId = _box.read('deviceId')?.toString() ?? deviceId;
    deviceName = _box.read('deviceName')?.toString() ?? deviceName;
    accountStatus = userController.accountStatus.value;

    // wallet from controller (not storage; storage can flash 0)
    walletBalance = _parseWallet(userController.walletBalance.value);
    if (walletBalance == 0) {
      walletBalance = _parseWallet(_box.read('walletBalance'));
    }
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      if (!mounted) return;
      setState(() => walletBalance = _parseWallet(val));
    });

    _loadSavedBids();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    digitController.dispose();
    amountController.dispose();
    _digitFocus.dispose();
    _amountFocus.dispose();
    _walletWorker?.dispose();
    super.dispose();
  }

  // -------------------- storage helpers --------------------
  void _loadSavedBids() {
    final dynamic saved = _box.read('placedBids');
    if (saved is List) {
      final parsed = saved
          .whereType<Map>()
          .map(
            (e) => {
              'digit': e['digit']?.toString() ?? '',
              'amount': e['amount']?.toString() ?? '',
              'type': e['type']?.toString() ?? '',
            },
          )
          .where(
            (m) =>
                m['digit']!.isNotEmpty &&
                m['amount']!.isNotEmpty &&
                m['type']!.isNotEmpty,
          )
          .toList();
      setState(() => bids = parsed);
    }
  }

  void _saveBids() => _box.write('placedBids', bids);

  // -------------------- messages --------------------
  void _showMessage(String msg, {bool isError = false}) {
    _hideTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = msg;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _messageToShow = null);
    });
  }

  void _clearMessage() {
    _hideTimer?.cancel();
    if (mounted) setState(() => _messageToShow = null);
  }

  // -------------------- add/remove bids --------------------
  Future<void> _addBid() async {
    _clearMessage();

    if (_biddingClosed) {
      _showMessage('Bidding is closed for this slot.', isError: true);
      return;
    }

    final digit = digitController.text.trim();
    final amount = amountController.text.trim();

    if (digit.isEmpty || amount.isEmpty) {
      _showMessage('Please fill in all fields.', isError: true);
      return;
    }
    if (!Single_Pana.contains(digit)) {
      _showMessage('Please enter a valid Single Panna number.', isError: true);
      return;
    }
    final intAmount = int.tryParse(amount);
    if (intAmount == null || intAmount < _minBet || intAmount > _maxBet) {
      _showMessage(
        'Amount must be between $_minBet and $_maxBet.',
        isError: true,
      );
      return;
    }

    // wallet check with new/updated total
    final existingIdx = bids.indexWhere(
      (e) => e['digit'] == digit && e['type'] == selectedGameType,
    );
    int currentTotal = _getTotalPoints();
    if (existingIdx != -1) {
      currentTotal -= int.tryParse(bids[existingIdx]['amount'] ?? '0') ?? 0;
    }
    final nextTotal = currentTotal + intAmount;
    if (nextTotal > walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    setState(() {
      if (existingIdx != -1) {
        final cur = int.tryParse(bids[existingIdx]['amount']!) ?? 0;
        bids[existingIdx]['amount'] = (cur + intAmount).toString();
        _showMessage('Updated amount for Panna: $digit.');
      } else {
        bids.add({
          'digit': digit,
          'amount': intAmount.toString(),
          'type': selectedGameType,
        });
        _showMessage('Added bid: Panna $digit, Amount $intAmount.');
      }
      digitController.clear();
      amountController.clear();
      _digitFocus.requestFocus();
      _saveBids();
    });
  }

  void _removeBid(int index) {
    _clearMessage();
    setState(() => bids.removeAt(index));
    _saveBids();
    _showMessage('Bid removed from list.');
  }

  int _getTotalPoints() =>
      bids.fold(0, (sum, e) => sum + (int.tryParse(e['amount'] ?? '0') ?? 0));

  // -------------------- confirm & submit --------------------
  void _showBidConfirmationDialog() {
    _clearMessage();

    if (bids.isEmpty) {
      _showMessage('Please add at least one bid to confirm.', isError: true);
      return;
    }
    if (_biddingClosed) {
      _showMessage('Bidding is closed for this slot.', isError: true);
      return;
    }

    // refresh latest wallet from GetX before check
    final latest = _parseWallet(userController.walletBalance.value);
    if (latest != walletBalance) setState(() => walletBalance = latest);

    final totalPoints = _getTotalPoints();
    if (totalPoints > walletBalance) {
      _showMessage('Insufficient wallet balance for all bids.', isError: true);
      return;
    }

    // Map to dialog shape: digit/points/type
    final dialogRows = bids
        .map(
          (e) => {
            'digit': e['digit']!,
            'pana': '',
            'points': e['amount']!,
            'type': e['type']!,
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
        bids: dialogRows,
        totalBids: dialogRows.length,
        totalBidsAmount: totalPoints,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - totalPoints).toString(),
        gameId: widget.gameId.toString(), // TYPE id as string
        gameType: widget.gameType, // "singlePana"
        onConfirm: () async {
          final ok = await _placeFinalBids();
          if (ok && mounted) {
            setState(() => bids.clear());
            _saveBids();
          }
        },
      ),
    );
  }

  Market _detectMarket() {
    final s = ('${widget.title} ${widget.gameName}').toLowerCase();
    return s.contains('jackpot') ? Market.jackpot : Market.starline;
  }

  Future<bool> _placeFinalBids() async {
    if (!mounted) return false;

    // build digit->amount map for current type
    final Map<String, String> bidPayload = {};
    int batchTotal = 0;
    for (final e in bids) {
      if ((e['type'] ?? '').toUpperCase() == selectedGameType.toUpperCase()) {
        final d = e['digit'] ?? '';
        final a = int.tryParse(e['amount'] ?? '0') ?? 0;
        if (d.isNotEmpty && a > 0) {
          bidPayload[d] = a.toString();
          batchTotal += a;
        }
      }
    }

    if (bidPayload.isEmpty) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'No valid bids for the selected game type.',
        ),
      );
      return false;
    }

    if ((accessToken).isEmpty || (registerId).isEmpty) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Authentication error. Please log in again.',
        ),
      );
      return false;
    }

    final service = StarlineBidService(_box); // unified
    try {
      final market = _detectMarket();

      final result = await service.placeFinalBids(
        market: market,
        accessToken: accessToken,
        registerId: registerId,
        deviceId: deviceId,
        deviceName: deviceName,
        accountStatus: accountStatus,
        bidAmounts: bidPayload,
        gameId: widget.gameId, // TYPE id (int here; service sends string)
        gameType: widget.gameType, // "singlePana"
        totalBidAmount: batchTotal,
      );

      if (!mounted) return false;

      final bool success = result['status'] == true;
      if (success) {
        // Prefer server wallet if available
        final dynamic updatedBalanceRaw =
            result['updatedWalletBalance'] ??
            result['data']?['updatedWalletBalance'] ??
            result['data']?['wallet_balance'];

        final int newBal = _parseWallet(updatedBalanceRaw) == 0
            ? (walletBalance - batchTotal)
            : _parseWallet(updatedBalanceRaw);

        setState(() => walletBalance = newBal);
        await service.updateWalletBalance(newBal);
        userController.walletBalance.value = newBal.toString();

        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );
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
      log('Error during bid placement: $e', name: 'StarlineSinglePannaSubmit');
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

  // -------------------- UI --------------------
  @override
  Widget build(BuildContext context) {
    final total = _getTotalPoints();
    final canSubmit = bids.isNotEmpty;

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
                    widget.selectionStatus ? 'OPEN' : 'CLOSE',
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
                          const _RowLabel('Single Panna'),
                          const SizedBox(height: 8),
                          _CapsuleAutocomplete(
                            controller: digitController,
                            focusNode: _digitFocus,
                            hint: 'e.g., 123',
                            radius: _radius,
                            options: Single_Pana,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onTap: _clearMessage,
                            onSelected: (_) => _amountFocus.requestFocus(),
                            onSubmitted: () => _amountFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          const _RowLabel('Enter Points'),
                          const SizedBox(height: 8),
                          _CapsuleField(
                            controller: amountController,
                            focusNode: _amountFocus,
                            hint: '10 – 1000',
                            radius: _radius,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            onTap: _clearMessage,
                            onSubmitted: () => _addBid(),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _addBid,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primary,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(_radius),
                                ),
                              ),
                              child: const Text(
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
                                  'Panna',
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
                          if (bids.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No bids yet. Add some data!',
                                style: TextStyle(color: _muted),
                              ),
                            )
                          else
                            ...bids.asMap().entries.map((e) {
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
                                        onPressed: () => _removeBid(i),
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
                      _StatChip(title: 'Bids', value: '${bids.length}'),
                      const SizedBox(width: 10),
                      _StatChip(title: 'Points', value: '$total'),
                      const Spacer(),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: canSubmit
                              ? _showBidConfirmationDialog
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: canSubmit ? _primary : Colors.grey,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(_radius),
                            ),
                          ),
                          child: const Text(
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
