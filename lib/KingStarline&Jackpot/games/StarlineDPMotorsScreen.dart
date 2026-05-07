import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/KingStarline&Jackpot/StarlineBidService.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';
import '../../ulits/Constents.dart';

class StarlineDPMotorsScreen extends StatefulWidget {
  final String title;
  final String gameCategoryType; // e.g. "dpMotor" (backend key)
  final int gameId; // TYPE id (sent as STRING)
  final String gameName; // label

  const StarlineDPMotorsScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
  });

  @override
  State<StarlineDPMotorsScreen> createState() => _StarlineDPMotorsScreenState();
}

class _StarlineDPMotorsScreenState extends State<StarlineDPMotorsScreen> {
  // ---- Theme ----
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _primary = const Color(0xFFD24A45);
  final Color _border = const Color(0xFFE5E7EB);
  final double _radius = 22;

  // UI-only tag; API me sessionType field ka use sirf DP-motor prefetch ke liye
  String selectedGameBetType = "OPEN";

  final TextEditingController bidController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();
  final FocusNode _digitFocus = FocusNode();
  final FocusNode _pointsFocus = FocusNode();

  // entries from dp-motor-pana -> [{digit, amount, type, gameType}]
  final List<Map<String, String>> addedEntries = [];

  late final GetStorage storage;
  late final StarlineBidService _bidService;

  late String accessToken;
  late String registerId;
  late String preferredLanguage;
  bool accountStatus = false;
  int walletBalance = 0;

  final String _deviceId =
      GetStorage().read('deviceId')?.toString() ?? 'flutter_device';
  final String _deviceName =
      GetStorage().read('deviceName')?.toString() ?? 'Flutter_App';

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

    // initial wallet from controller -> storage fallback
    walletBalance = _parseWallet(userController.walletBalance.value);
    if (walletBalance == 0) {
      walletBalance = _parseWallet(storage.read('walletBalance'));
    }

    // live wallet sync (no random 0)
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      if (!mounted) return;
      final parsed = _parseWallet(val);
      if (parsed != walletBalance) setState(() => walletBalance = parsed);
    });
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    preferredLanguage = storage.read('selectedLanguage') ?? 'en';

    // backup storage listener
    storage.listenKey('walletBalance', (value) {
      final parsed = _parseWallet(value);
      if (mounted && parsed != walletBalance)
        setState(() => walletBalance = parsed);
    });
  }

  @override
  void dispose() {
    bidController.dispose();
    pointsController.dispose();
    _digitFocus.dispose();
    _pointsFocus.dispose();
    _messageDismissTimer?.cancel();
    _walletWorker?.dispose();
    super.dispose();
  }

  // ---------------- messaging ----------------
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
  }

  // ---------------- market detect ----------------
  Market _detectMarket() {
    final s = ('${widget.title} ${widget.gameName}').toLowerCase();
    return s.contains('jackpot') ? Market.jackpot : Market.starline;
  }

  // ---------------- add via dp-motor API ----------------
  Future<void> _addEntry() async {
    _clearMessage();
    if (_isApiCalling) return;

    final digit = bidController.text.trim();
    final amount = pointsController.text.trim();

    if (digit.isEmpty) {
      _showMessage('Please enter a number.', isError: true);
      return;
    }
    if (digit.length < 3 || digit.length > 7 || int.tryParse(digit) == null) {
      _showMessage('Please enter a valid number (3–7 digits).', isError: true);
      return;
    }
    final uniqueDigits = digit.split('').toSet();
    if (uniqueDigits.length < 2) {
      _showMessage(
        'The number must contain at least two unique digits.',
        isError: true,
      );
      return;
    }
    if (amount.isEmpty) {
      _showMessage('Please enter an Amount.', isError: true);
      return;
    }
    final int? parsedAmount = int.tryParse(amount);
    if (parsedAmount == null || parsedAmount < 10 || parsedAmount > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }

    setState(() => _isApiCalling = true);

    try {
      final uri = Uri.parse('${Constant.apiEndpoint}dp-motor-pana');
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $accessToken',
        'deviceId': _deviceId,
        'deviceName': _deviceName,
        'accessStatus': accountStatus ? '1' : '0',
      };
      final body = jsonEncode({
        "digit": int.parse(digit),
        "sessionType": selectedGameBetType
            .toLowerCase(), // UI-only for this prefetch
        "amount": parsedAmount,
      });

      final response = await http.post(uri, headers: headers, body: body);
      if (!mounted) return;

      final Map<String, dynamic> responseData = jsonDecode(response.body);
      log('DP Motors fetch: $responseData');

      if (response.statusCode == 200 && responseData['status'] == true) {
        final List<dynamic> info = responseData['info'] ?? [];
        if (info.isEmpty) {
          _showMessage('No valid bids found for this number.', isError: true);
        } else {
          int added = 0;
          setState(() {
            for (final item in info) {
              final pana = item['pana']?.toString() ?? '';
              final amtStr = item['amount']?.toString() ?? amount;
              if (pana.isEmpty) continue;

              // Merge duplicates (same digit & same OPEN type)
              final idx = addedEntries.indexWhere(
                (e) => e['digit'] == pana && e['type'] == selectedGameBetType,
              );
              final add = int.tryParse(amtStr) ?? parsedAmount;
              if (idx != -1) {
                final old =
                    int.tryParse(addedEntries[idx]['amount'] ?? '0') ?? 0;
                addedEntries[idx]['amount'] = (old + add).toString();
              } else {
                addedEntries.add({
                  "digit": pana,
                  "amount": add.toString(),
                  "type": selectedGameBetType, // "OPEN"
                  "gameType": widget.gameCategoryType,
                });
              }
              added++;
            }
            bidController.clear();
            pointsController.clear();
            _pointsFocus.requestFocus();
          });

          if (added > 0) {
            _showMessage('Added $added bids from API response.');
          } else {
            _showMessage('All bids already exist.', isError: true);
          }
        }
      } else {
        _showMessage(
          responseData['msg'] ??
              'Bid request failed with status: ${response.statusCode}',
          isError: true,
        );
      }
    } catch (e) {
      log('Error fetching bids: $e', name: 'StarlineDPMotorsScreenAPIError');
      _showMessage('An unexpected error occurred: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isApiCalling = false);
    }
  }

  // ---------------- remove ----------------
  void _removeEntry(int index) {
    _clearMessage();
    if (_isApiCalling || index < 0 || index >= addedEntries.length) return;

    final removedEntry = addedEntries[index];
    setState(() {
      addedEntries.removeAt(index);
    });
    _showMessage(
      'Removed bid: Number ${removedEntry['digit']}, Type ${removedEntry['type']}.',
    );
  }

  // ---------------- totals ----------------
  int _getTotalPoints() {
    return addedEntries.fold(
      0,
      (sum, item) => sum + (int.tryParse(item['amount'] ?? '0') ?? 0),
    );
  }

  int _getTotalPointsForSelectedGameType() {
    return addedEntries
        .where(
          (e) =>
              (e["type"] ?? "").toUpperCase() ==
              selectedGameBetType.toUpperCase(),
        )
        .fold(
          0,
          (sum, item) => sum + (int.tryParse(item['amount'] ?? '0') ?? 0),
        );
  }

  // ---------------- confirm ----------------
  void _showConfirmationDialog() {
    _clearMessage();
    if (_isApiCalling) return;

    // sync latest wallet before guard
    final latest = _parseWallet(userController.walletBalance.value);
    if (latest != walletBalance) setState(() => walletBalance = latest);

    final int totalPointsForCurrentType = _getTotalPointsForSelectedGameType();
    if (totalPointsForCurrentType == 0) {
      _showMessage('No bids added to submit.', isError: true);
      return;
    }
    if (walletBalance < totalPointsForCurrentType) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final String formattedDate = DateFormat(
      'dd MMM yyyy, hh:mm a',
    ).format(DateTime.now());

    final List<Map<String, String>> bidsToShowInDialog = addedEntries
        .where(
          (e) =>
              (e["type"] ?? "").toUpperCase() ==
              selectedGameBetType.toUpperCase(),
        )
        .map(
          (bid) => {
            "digit": bid['digit']!,
            "points": bid['amount']!,
            "type": "${bid['gameType']} (${bid['type']})",
            "pana": bid['digit']!,
            "jodi": "",
          },
        )
        .toList();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.gameName,
        gameDate: formattedDate,
        bids: bidsToShowInDialog,
        totalBids: bidsToShowInDialog.length,
        totalBidsAmount: totalPointsForCurrentType,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - totalPointsForCurrentType)
            .toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          setState(() => _isApiCalling = true);
          await _placeFinalBids();
          if (mounted) setState(() => _isApiCalling = false);
        },
      ),
    );
  }

  // ---------------- submit ----------------
  Future<bool> _placeFinalBids() async {
    // Build payload only for OPEN (selected type)
    final Map<String, String> bidPayload = {};
    int currentBatchTotalPoints = 0;

    for (final entry in addedEntries) {
      if ((entry["type"] ?? "").toUpperCase() ==
          selectedGameBetType.toUpperCase()) {
        final String digit = entry["digit"] ?? "";
        final String amount = entry["amount"] ?? "0";
        if (digit.isNotEmpty && int.tryParse(amount) != null) {
          bidPayload[digit] = amount;
          currentBatchTotalPoints += int.parse(amount);
        }
      }
    }

    if (bidPayload.isEmpty) {
      if (!mounted) return false;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'No valid bids for the selected game type.',
        ),
      );
      return false;
    }

    if (accessToken.isEmpty || registerId.isEmpty) {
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

    try {
      final market = _detectMarket();

      final result = await _bidService.placeFinalBids(
        market: market,
        accessToken: accessToken,
        registerId: registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: accountStatus,
        bidAmounts: bidPayload,
        gameType: widget.gameCategoryType,
        gameId: widget.gameId, // TYPE id (sent as STRING)
        totalBidAmount: currentBatchTotalPoints,
      );

      if (!mounted) return false;

      if (result['status'] == true) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );

        // wallet balance (prefer server)
        final dynamic updatedBalanceRaw =
            result['updatedWalletBalance'] ??
            result['data']?['updatedWalletBalance'] ??
            result['data']?['wallet_balance'];

        final int updatedBalance = _parseWallet(updatedBalanceRaw) == 0
            ? (walletBalance - currentBatchTotalPoints)
            : _parseWallet(updatedBalanceRaw);

        setState(() => walletBalance = updatedBalance);
        await _bidService.updateWalletBalance(updatedBalance);
        userController.walletBalance.value = updatedBalance.toString();

        // Remove only submitted type
        setState(() {
          addedEntries.removeWhere(
            (e) =>
                (e["type"] ?? "").toUpperCase() ==
                selectedGameBetType.toUpperCase(),
          );
        });
        return true;
      } else {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(
            errorMessage: result['msg'] ?? 'Something went wrong',
          ),
        );
        return false;
      }
    } catch (e) {
      log(
        'Error during bid placement: $e',
        name: 'StarlineDPMotorsScreenBidError',
      );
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

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    final totalBids = addedEntries.length;
    final totalPoints = _getTotalPoints();
    final totalPointsForSelectedType = _getTotalPointsForSelectedGameType();
    final canSubmit = !_isApiCalling && totalPointsForSelectedType > 0;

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
            style: GoogleFonts.poppins(
              color: Colors.black,
              fontWeight: FontWeight.w700,
              fontSize: 16,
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
                  _Card(
                    radius: _radius,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Session: $selectedGameBetType',
                            style: TextStyle(color: _muted, fontSize: 12.5),
                          ),
                          const SizedBox(height: 8),
                          const _RowLabel('Enter Number (3–7 digits)'),
                          const SizedBox(height: 8),
                          _CapsuleField(
                            controller: bidController,
                            focusNode: _digitFocus,
                            hint: 'e.g., 1256',
                            radius: _radius,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(7),
                            ],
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
                            onSubmitted: _addEntry,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isApiCalling
                                    ? Colors.grey
                                    : _primary,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(_radius),
                                ),
                              ),
                              onPressed: _isApiCalling ? null : _addEntry,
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
                                  'Number',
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
                          if (addedEntries.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No data added yet',
                                style: TextStyle(color: _muted),
                              ),
                            )
                          else
                            ...addedEntries.asMap().entries.map((e) {
                              final i = e.key;
                              final entry = e.value;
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
                                          entry['digit'] ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          entry['amount'] ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          entry['type'] ?? 'OPEN',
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

              // ---- Sticky Bottom Bar ----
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

/* ---------- Reusable UI bits (same as other updated screens) ---------- */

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
      border: Border.all(color: Color(0xFFF1F1F1)),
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
  final VoidCallback? onSubmitted;

  const _CapsuleField({
    required this.controller,
    this.focusNode,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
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
