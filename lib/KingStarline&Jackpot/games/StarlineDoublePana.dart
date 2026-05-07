import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../Helper/UserController.dart';
import '../../../components/AnimatedMessageBar.dart';
import '../../../components/BidConfirmationDialog.dart';
import '../../../components/BidFailureDialog.dart';
import '../../../components/BidSuccessDialog.dart';
import '../StarlineBidService.dart';

class StarlineDoublePanaBetScreen extends StatefulWidget {
  final String title;
  final String gameCategoryType; // "doublePana"
  final int gameId;
  final String gameName;
  final bool selectionStatus;

  const StarlineDoublePanaBetScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
    required this.selectionStatus,
  });

  @override
  State<StarlineDoublePanaBetScreen> createState() =>
      _StarlineDoublePanaBetScreenState();
}

class _StarlineDoublePanaBetScreenState
    extends State<StarlineDoublePanaBetScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFD24A45);
  final double _radius = 22;

  // ---------- session (UI only) ----------
  List<String> sessionOptions = [];
  String selectedGameBetType = "Open"; // default OPEN
  String get _sessionUpper => selectedGameBetType.toUpperCase(); // OPEN/CLOSE

  // ---------- inputs ----------
  final TextEditingController digitController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();
  final FocusNode _digitFocus = FocusNode();
  final FocusNode _pointsFocus = FocusNode();

  // valid double-pana list
  static const List<String> doublePanaOptions = [
    "100",
    "110",
    "112",
    "113",
    "114",
    "115",
    "116",
    "117",
    "118",
    "119",
    "122",
    "133",
    "144",
    "155",
    "166",
    "177",
    "188",
    "199",
    "200",
    "220",
    "223",
    "224",
    "225",
    "226",
    "227",
    "228",
    "229",
    "233",
    "244",
    "255",
    "266",
    "277",
    "288",
    "299",
    "300",
    "330",
    "334",
    "335",
    "336",
    "337",
    "338",
    "339",
    "344",
    "355",
    "366",
    "377",
    "388",
    "399",
    "400",
    "440",
    "445",
    "446",
    "447",
    "448",
    "449",
    "455",
    "466",
    "477",
    "488",
    "499",
    "500",
    "550",
    "556",
    "557",
    "558",
    "559",
    "566",
    "577",
    "588",
    "599",
    "600",
    "660",
    "667",
    "668",
    "669",
    "677",
    "688",
    "699",
    "700",
    "770",
    "778",
    "779",
    "788",
    "799",
    "800",
    "880",
    "889",
    "899",
    "900",
    "990",
  ];

  /// ✅ SINGLE ENTRY ONLY
  /// {digit, amount, type:"OPEN"/"CLOSE", gameType:"doublePana"}
  Map<String, String>? _entry;

  // ---------- services / auth ----------
  final GetStorage storage = GetStorage();
  late final StarlineBidService _bidService;

  late String accessToken;
  late String registerId;
  bool accountStatus = false;

  // wallet
  int walletBalance = 0;
  Worker? _walletWorker;

  // device (fallbacks)
  final String _deviceId = 'flutter_device';
  final String _deviceName = 'Flutter_App';

  // msg bar
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  bool _isApiCalling = false;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // ---------- utils ----------
  int _parseWallet(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _bidService = StarlineBidService(storage);

    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;

    // wallet from controller (not storage to avoid 0-flash)
    walletBalance = _parseWallet(userController.walletBalance.value);
    if (walletBalance == 0) {
      walletBalance = _parseWallet(storage.read('walletBalance'));
    }
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      if (!mounted) return;
      setState(() => walletBalance = _parseWallet(val));
    });

    _setupSessionOptions();
  }

  @override
  void didUpdateWidget(covariant StarlineDoublePanaBetScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectionStatus != oldWidget.selectionStatus) {
      _setupSessionOptions();
    }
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

  void _setupSessionOptions() {
    setState(() {
      sessionOptions = widget.selectionStatus ? ["Open", "Close"] : ["Close"];
      if (!sessionOptions.contains(selectedGameBetType)) {
        selectedGameBetType = sessionOptions.first;
      }
      // keep entry label in sync
      if (_entry != null) _entry!['type'] = _sessionUpper;
    });
  }

  // ---------- messages ----------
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

  // ---------- helpers ----------
  int _totalPoints() => int.tryParse(_entry?['amount'] ?? '0') ?? 0;

  // ---------- add/remove (SINGLE ENTRY) ----------
  void _addEntry() {
    if (_isApiCalling) return;
    _clearMessage();

    final digit = digitController.text.trim();
    final pointsStr = pointsController.text.trim();

    if (digit.length != 3 ||
        int.tryParse(digit) == null ||
        !doublePanaOptions.contains(digit)) {
      _showMessage(
        'Enter a valid Double Panna (3-digit) number.',
        isError: true,
      );
      return;
    }

    final pts = int.tryParse(pointsStr);
    if (pts == null || pts < 10 || pts > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }

    // wallet guard
    if (pts > walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    setState(() {
      _entry = {
        "digit": digit,
        "amount": pointsStr,
        "type": _sessionUpper, // UI label only
        "gameType": widget.gameCategoryType,
      };
      digitController.clear();
      pointsController.clear();
    });

    _showMessage('Added: $digit ($_sessionUpper)');
    _pointsFocus.requestFocus();
  }

  void _removeEntry() {
    if (_isApiCalling) return;
    final removed = _entry?['digit'];
    setState(() => _entry = null);
    _showMessage('Removed: $removed ($_sessionUpper)');
  }

  // ---------- submit (single) ----------
  void _submitSingle() {
    if (_entry == null) {
      _showMessage('No bid added.', isError: true);
      return;
    }

    // refresh latest wallet before check
    final latest = _parseWallet(userController.walletBalance.value);
    if (latest != walletBalance) setState(() => walletBalance = latest);

    final amt = int.tryParse(_entry!['amount'] ?? '0') ?? 0;
    if (walletBalance < amt) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    if (accessToken.isEmpty || registerId.isEmpty) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Authentication error. Please log in again.',
        ),
      );
      return;
    }

    final rows = [
      {
        "digit": _entry!['digit']!,
        "points": _entry!['amount']!,
        "type": _entry!['type']!,
        "pana": _entry!['digit']!, // compatibility
      },
    ];
    final whenStr = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final totalPoints = amt;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: "${widget.gameName}, Double Pana",
        gameDate: whenStr,
        bids: rows,
        totalBids: 1,
        totalBidsAmount: totalPoints,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - totalPoints).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isApiCalling = true);

          try {
            final res = await _bidService.placeFinalBids(
              market: Market.starline, // default starline
              accessToken: accessToken,
              registerId: registerId,
              deviceId: _deviceId,
              deviceName: _deviceName,
              accountStatus: accountStatus,
              bidAmounts: {_entry!['digit']!: _entry!['amount']!},
              gameType: widget.gameCategoryType,
              gameId: widget.gameId,
              totalBidAmount: totalPoints,
            );

            if (!mounted) return;

            if (res['status'] == true) {
              // Prefer server wallet if available
              final dynamic updatedBalanceRaw =
                  res['updatedWalletBalance'] ??
                  res['data']?['updatedWalletBalance'] ??
                  res['data']?['wallet_balance'];

              final int newBal = _parseWallet(updatedBalanceRaw) == 0
                  ? (walletBalance - totalPoints)
                  : _parseWallet(updatedBalanceRaw);

              setState(() {
                walletBalance = newBal;
                _entry = null;
              });
              await _bidService.updateWalletBalance(newBal);
              userController.walletBalance.value = newBal.toString();

              await showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => const BidSuccessDialog(),
              );
            } else {
              await showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => BidFailureDialog(
                  errorMessage: (res['msg'] ?? 'Something went wrong')
                      .toString(),
                ),
              );
            }
          } catch (_) {
            if (!mounted) return;
            await showDialog(
              context: context,
              barrierDismissible: false,
              builder: (_) => const BidFailureDialog(
                errorMessage:
                    'An unexpected error occurred during bid submission.',
              ),
            );
          } finally {
            if (mounted) setState(() => _isApiCalling = false);
          }
        },
      ),
    );
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final hasEntry = _entry != null;
    final totalPoints = _totalPoints();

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
            // Session selector / pill
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _SessionPill(
                text: sessionOptions.first,
                brand: sessionOptions.first == 'Open' ? Colors.green : _primary,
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
                          const _RowLabel('Double Panna'),
                          const SizedBox(height: 8),
                          _CapsuleAutocomplete(
                            controller: digitController,
                            focusNode: _digitFocus,
                            hint: 'e.g., 112',
                            radius: _radius,
                            options: doublePanaOptions,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onTap: _clearMessage,
                            onSelected: (_) => _pointsFocus.requestFocus(),
                            onSubmitted: () => _pointsFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          const _RowLabel('Enter Points'),
                          const SizedBox(height: 8),
                          _CapsuleField(
                            controller: pointsController,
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

                  // -------- Single Entry Card --------
                  _Card(
                    radius: _radius,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Bid',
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
                          if (!hasEntry)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No bid yet. Add one!',
                                style: TextStyle(color: _muted),
                              ),
                            )
                          else
                            Container(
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
                                        _entry!['digit']!,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        _entry!['amount']!,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        _entry!['type']!,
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
                                          : _removeEntry,
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
                      _StatChip(title: 'Bids', value: hasEntry ? '1' : '0'),
                      const SizedBox(width: 10),
                      _StatChip(title: 'Points', value: '$totalPoints'),
                      const Spacer(),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: (hasEntry && !_isApiCalling)
                              ? _submitSingle
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: (hasEntry && !_isApiCalling)
                                ? _primary
                                : Colors.grey,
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
                  title: Text(opt, style: GoogleFonts.poppins(fontSize: 14)),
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

class _SessionToggle extends StatelessWidget {
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final Color brand;
  const _SessionToggle({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.brand,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: brand.withOpacity(.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: brand.withOpacity(.18)),
      ),
      child: Row(
        children: options.map((opt) {
          final sel = opt == value;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => onChanged(opt),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: sel ? brand : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  opt,
                  style: TextStyle(
                    color: sel ? Colors.white : brand,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SessionPill extends StatelessWidget {
  final String text;
  final Color brand;
  const _SessionPill({required this.text, required this.brand, super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: brand.withOpacity(.08),
      border: Border.all(color: brand.withOpacity(.22)),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: brand,
        fontWeight: FontWeight.w800,
        fontSize: 12.5,
        letterSpacing: .2,
      ),
    ),
  );
}
