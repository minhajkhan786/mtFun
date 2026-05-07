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

class StarlineSpDpTpScreen extends StatefulWidget {
  final String screenTitle;
  final int gameId; // TYPE id to send in place-bid
  final String gameType; // e.g. "SPDPTP"

  const StarlineSpDpTpScreen({
    Key? key,
    required this.screenTitle,
    required this.gameId,
    required this.gameType,
  }) : super(key: key);

  @override
  State<StarlineSpDpTpScreen> createState() => _StarlineSpDpTpScreenState();
}

class _StarlineSpDpTpScreenState extends State<StarlineSpDpTpScreen> {
  // ---- Theme ----
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _primary = const Color(0xFFD24A45);
  final Color _border = const Color(0xFFE5E7EB);
  final double _radius = 22;

  final TextEditingController _pointsController = TextEditingController();
  final TextEditingController _pannaController = TextEditingController();
  final FocusNode _digitFocus = FocusNode();
  final FocusNode _pointsFocus = FocusNode();

  // Single selection (SP/DP/TP)
  String _category = 'SP'; // default
  final List<String> _categories = const ['SP', 'DP', 'TP'];

  // Session label (UI only)
  static const String _sessionLabel = 'OPEN';

  /// Each row: { digit: "pana", amount: "points", category: "SP|DP|TP" }
  final List<Map<String, String>> _bids = [];

  static const int _minBet = 10;
  static const int _maxBet = 1000;

  int walletBalance = 0;
  String accessToken = '';
  String registerId = '';
  String preferredLanguage = 'en';
  bool accountStatus = false;

  final GetStorage storage = GetStorage();
  late final StarlineBidService _bidService;

  String get _deviceId =>
      storage.read('deviceId')?.toString() ?? 'flutter_device';
  String get _deviceName =>
      storage.read('deviceName')?.toString() ?? 'Flutter_App';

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
    _bidService = StarlineBidService(storage);
    _loadInitialData();

    // initial wallet (controller -> storage fallback)
    walletBalance = _parseWallet(userController.walletBalance.value);
    if (walletBalance == 0) {
      walletBalance = _parseWallet(storage.read('walletBalance'));
    }

    // live wallet sync (no 0 reset)
    _walletWorker = ever<String>(userController.walletBalance, (val) {
      if (!mounted) return;
      setState(() => walletBalance = _parseWallet(val));
    });
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    preferredLanguage = storage.read('selectedLanguage') ?? 'en';

    // backup storage listener (rare)
    storage.listenKey('walletBalance', (val) {
      final parsed = _parseWallet(val);
      if (mounted && parsed != walletBalance) {
        setState(() => walletBalance = parsed);
      }
    });
  }

  @override
  void dispose() {
    _pointsController.dispose();
    _pannaController.dispose();
    _digitFocus.dispose();
    _pointsFocus.dispose();
    _messageDismissTimer?.cancel();
    _walletWorker?.dispose();
    super.dispose();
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

  int _getTotalPoints() {
    return _bids.fold(
      0,
      (sum, item) => sum + (int.tryParse(item['amount'] ?? '0') ?? 0),
    );
  }

  void _showConfirmationDialog() {
    _clearMessage();
    if (_isApiCalling) return;
    if (_bids.isEmpty) {
      _showMessage('Please add bids before submitting.', isError: true);
      return;
    }

    // Sync latest wallet before final check
    final latest = _parseWallet(userController.walletBalance.value);
    if (latest != walletBalance) setState(() => walletBalance = latest);

    final total = _getTotalPoints();
    if (walletBalance < total) {
      _showMessage(
        'Insufficient wallet balance to place this bid.',
        isError: true,
      );
      return;
    }

    // map rows for confirmation table
    final validRows = _bids
        .where(
          (b) =>
              (b['digit']?.isNotEmpty ?? false) &&
              (b['amount']?.isNotEmpty ?? false),
        )
        .map(
          (b) => {
            'digit': b['digit']!,
            'points': b['amount']!,
            'type': '$_sessionLabel (${b['category']})', // OPEN (SP/DP/TP)
            'pana': b['digit']!,
            'jodi': '',
          },
        )
        .toList();

    if (validRows.isEmpty) {
      _showMessage('No valid bids to submit.', isError: true);
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.screenTitle,
        bids: validRows,
        totalBids: validRows.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - total).toString(),
        gameDate: DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now()),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType, // "SPDPTP"
        onConfirm: () async {
          setState(() => _isApiCalling = true);
          await _placeFinalBids();
          if (mounted) setState(() => _isApiCalling = false);
        },
      ),
    );
  }

  Future<bool> _placeFinalBids() async {
    // Build payload: digit -> amount
    final Map<String, String> payload = {};
    int total = 0;
    for (final b in _bids) {
      final d = b['digit'] ?? '';
      final a = int.tryParse(b['amount'] ?? '0') ?? 0;
      if (d.isNotEmpty && a > 0) {
        payload[d] = a.toString();
        total += a;
      }
    }

    if (payload.isEmpty) {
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
      final lower = widget.screenTitle.toLowerCase();
      final market = lower.contains('starline')
          ? Market.starline
          : (lower.contains('jackpot') ? Market.jackpot : Market.starline);

      final result = await _bidService.placeFinalBids(
        market: market,
        accessToken: accessToken,
        registerId: registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: accountStatus,
        bidAmounts: payload,
        gameId: widget.gameId,
        gameType: widget.gameType, // "SPDPTP"
        totalBidAmount: total,
      );

      if (!mounted) return false;

      if (result['status'] == true) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );

        final data = result['data'];
        final dynamic serverBal = (data is Map)
            ? (data['updatedWalletBalance'] ?? data['wallet_balance'])
            : null;
        final newBal = _parseWallet(serverBal) == 0
            ? (walletBalance - total)
            : _parseWallet(serverBal);

        await _bidService.updateWalletBalance(newBal);
        userController.walletBalance.value = newBal.toString();

        if (mounted) {
          setState(() {
            walletBalance = newBal;
            _bids.clear();
          });
        }
        return true;
      } else {
        final msg = result['msg']?.toString() ?? 'Something went wrong';
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: msg),
        );
        return false;
      }
    } catch (e) {
      log(
        'Error during bid placement: $e',
        name: 'StarlineSpDpTpScreenBidError',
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

  // ---------- Bulk helpers ----------
  Future<List<String>> _fetchBulkPannaBids({
    required int digit,
    required int amount,
    required String sessionType, // 'sp' | 'dp' | 'tp'
    required String apiEndpoint,
    required String gameId,
    required String registerId,
  }) async {
    final uri = Uri.parse(apiEndpoint);

    final headers = <String, String>{
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': (storage.read('accountStatus') == true) ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization':
          'Bearer ${storage.read('accessToken')?.toString() ?? accessToken}',
    };

    final body = jsonEncode({
      "game_id": gameId,
      "register_id": registerId,
      "session_type": sessionType,
      "digit": digit,
      "amount": amount,
    });

    try {
      final response = await http.post(uri, headers: headers, body: body);
      final responseData = json.decode(response.body);

      log("API Response from $apiEndpoint: $responseData");

      if (response.statusCode == 200 && responseData['status'] == true) {
        final List<dynamic> info = responseData['info'] ?? [];
        return info.map<String>((item) => item['pana'].toString()).toList();
      } else {
        throw 'API Error: ${responseData['msg'] ?? 'Unknown error'}';
      }
    } catch (e) {
      log("Error fetching panna bids from $apiEndpoint: $e");
      throw 'Network/API Error: $e';
    }
  }

  Future<void> _addBid() async {
    _clearMessage();
    if (_isApiCalling) return;

    final digitText = _pannaController.text.trim();
    final pointsText = _pointsController.text.trim();

    if (digitText.isEmpty || digitText.length != 1) {
      _showMessage('Please enter a valid single digit (0-9).', isError: true);
      return;
    }
    final digit = int.tryParse(digitText);
    if (digit == null || digit < 0 || digit > 9) {
      _showMessage('Digit must be a number from 0 to 9.', isError: true);
      return;
    }

    final points = int.tryParse(pointsText);
    if (points == null || points < _minBet || points > _maxBet) {
      _showMessage(
        'Points must be between $_minBet and $_maxBet.',
        isError: true,
      );
      return;
    }

    setState(() => _isApiCalling = true);

    try {
      final apiMap = {
        'SP': '${Constant.apiEndpoint}single-pana-bulk',
        'DP': '${Constant.apiEndpoint}double-pana-bulk',
        'TP': '${Constant.apiEndpoint}triple-pana-bulk',
      };
      final endpoint = apiMap[_category]!;

      final list = await _fetchBulkPannaBids(
        digit: digit,
        amount: points,
        sessionType: _category.toLowerCase(), // 'sp' | 'dp' | 'tp'
        apiEndpoint: endpoint,
        gameId: widget.gameId.toString(),
        registerId: registerId,
      );

      int added = 0;
      setState(() {
        for (final pana in list) {
          // merge on (pana + category)
          final idx = _bids.indexWhere(
            (b) => b['digit'] == pana && b['category'] == _category,
          );
          if (idx != -1) {
            final old = int.tryParse(_bids[idx]['amount'] ?? '0') ?? 0;
            _bids[idx]['amount'] = (old + points).toString();
            added++;
          } else {
            _bids.add({
              'digit': pana,
              'amount': points.toString(),
              'category': _category, // ✅ correct field
            });
            added++;
          }
        }
        _pannaController.clear();
        _pointsController.clear();
        _pointsFocus.requestFocus();
      });

      if (added > 0) {
        _showMessage('$added bids added for $_category.');
      } else {
        _showMessage('All bids already exist.', isError: true);
      }
    } catch (e) {
      _showMessage('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isApiCalling = false);
    }
  }

  void _removeBid(int index) {
    if (_isApiCalling || index < 0 || index >= _bids.length) return;
    final removed = _bids[index];
    setState(() {
      _bids.removeAt(index);
    });
    _showMessage('Removed bid: ${removed['digit']}');
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final totalBids = _bids.length;
    final totalPoints = _getTotalPoints();
    final canSubmit = !_isApiCalling && totalBids > 0;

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
            widget.screenTitle,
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
                  // ---- Category segmented control ----
                  _Card(
                    radius: _radius,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _RowLabel('Choose Category'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: _categories.map((c) {
                              final selected = _category == c;
                              return ChoiceChip(
                                label: Text(
                                  c,
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                selected: selected,
                                selectedColor: _primary,
                                backgroundColor: Colors.white,
                                side: BorderSide(color: _border),
                                onSelected: (val) {
                                  if (!val || _isApiCalling) return;
                                  setState(() => _category = c);
                                  _clearMessage();
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Session: $_sessionLabel',
                            style: TextStyle(color: _muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ---- Inputs card ----
                  _Card(
                    radius: _radius,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _RowLabel('Enter Single Digit (0–9)'),
                          const SizedBox(height: 8),
                          _CapsuleField(
                            controller: _pannaController,
                            focusNode: _digitFocus,
                            hint: 'e.g., 7',
                            radius: _radius,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(1),
                            ],
                            onSubmitted: () => _pointsFocus.requestFocus(),
                          ),
                          const SizedBox(height: 14),
                          const _RowLabel('Enter Points'),
                          const SizedBox(height: 8),
                          _CapsuleField(
                            controller: _pointsController,
                            focusNode: _pointsFocus,
                            hint: '$_minBet – $_maxBet',
                            radius: _radius,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            onSubmitted: _addBid,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 46,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isApiCalling ? null : _addBid,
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

                  // ---- Bids Table ----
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
                                  'Category',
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
                                          b['amount'] ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          b['category'] ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          _sessionLabel,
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

/* ---------- Reusable UI bits ---------- */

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
