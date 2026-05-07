// lib/screens/half_sangam_b_board_screen.dart
import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../BidService.dart';
import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';

class HalfSangamBBoardScreen extends StatefulWidget {
  final String screenTitle; // e.g., "SRIDEVI NIGHT, HALF SANGAM"
  final String gameType; // "halfSangamB"
  final int gameId;
  final String gameName; // e.g., "SRIDEVI NIGHT"

  const HalfSangamBBoardScreen({
    Key? key,
    required this.screenTitle,
    required this.gameType,
    required this.gameId,
    required this.gameName,
  }) : super(key: key);

  @override
  State<HalfSangamBBoardScreen> createState() => _HalfSangamBBoardScreenState();
}

class _HalfSangamBBoardScreenState extends State<HalfSangamBBoardScreen> {
  // ---------- THEME ----------
  static const Color _bg = Color(0xFFF6F7FB);
  static const Color _brand = Color(0xFFD24A45); // same as updated screens
  static const Color _muted = Color(0xFF8B8F97);
  static const Color _border = Color(0xFFE8EAF0);
  final double _radius = 14;

  // ---------- Controllers & Focus (BUGFIX: dedicated, stable) ----------
  final TextEditingController _ankController = TextEditingController();
  final TextEditingController _pannaController = TextEditingController();
  final TextEditingController _pointsController = TextEditingController();

  final FocusNode _ankNode = FocusNode();
  final FocusNode _pannaNode = FocusNode();
  final FocusNode _pointsNode = FocusNode();

  // ---------- Local State ----------
  final List<Map<String, String>> _bids = []; // {ank, panna, points}
  final GetStorage _storage = GetStorage();
  late final BidService _bidService;

  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;
  int _walletBalance = 0;

  bool _isApiCalling = false;

  static const String _deviceId = 'test_device_id_flutter';
  static const String _deviceName = 'test_device_name_flutter';

  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  // Sorted Paana list (for autocomplete)
  static const List<String> _allPannas = [
    "100",
    "110",
    "111",
    "112",
    "113",
    "114",
    "115",
    "116",
    "117",
    "118",
    "119",
    "122",
    "222",
    "133",
    "333",
    "144",
    "444",
    "155",
    "555",
    "166",
    "666",
    "177",
    "777",
    "188",
    "888",
    "199",
    "999",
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

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // ---------- Lifecycle ----------
  @override
  void initState() {
    super.initState();
    log('HalfSangamB: initState');
    _bidService = BidService(_storage);
    _loadInitialData();
    _setupStorageListeners();
  }

  @override
  void dispose() {
    log('HalfSangamB: dispose');
    _ankController.dispose();
    _pannaController.dispose();
    _pointsController.dispose();
    _ankNode.dispose();
    _pannaNode.dispose();
    _pointsNode.dispose();
    _messageDismissTimer?.cancel();
    super.dispose();
  }

  // ---------- Init ----------
  Future<void> _loadInitialData() async {
    _accessToken = _storage.read('accessToken') ?? '';
    _registerId = _storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;

    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;
    if (mounted) setState(() {});
  }

  void _setupStorageListeners() {
    _storage.listenKey('accessToken', (v) {
      if (mounted) setState(() => _accessToken = (v ?? '').toString());
    });
    _storage.listenKey('registerId', (v) {
      if (mounted) setState(() => _registerId = (v ?? '').toString());
    });
    _storage.listenKey('accountStatus', (v) {
      if (mounted) setState(() => _accountStatus = v == true);
    });
    _storage.listenKey('walletBalance', (v) {
      if (!mounted) return;
      int parsed;
      if (v is int)
        parsed = v;
      else if (v is num)
        parsed = v.toInt();
      else
        parsed = int.tryParse(v?.toString() ?? '0') ?? 0;
      setState(() => _walletBalance = parsed);
    });
  }

  // ---------- Message bar ----------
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

  // ---------- Helpers ----------
  int _getTotalPoints() =>
      _bids.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));

  // ---------- Add / Remove ----------
  void _addBid() {
    _clearMessage();
    if (_isApiCalling) return;

    final ank = _ankController.text.trim();
    final panna = _pannaController.text.trim();
    final points = _pointsController.text.trim();

    if (ank.length != 1 || int.tryParse(ank) == null) {
      _showMessage('Ank must be exactly 1 digit (0–9).', isError: true);
      _ankNode.requestFocus();
      return;
    }
    final ankVal = int.parse(ank);
    if (ankVal < 0 || ankVal > 9) {
      _showMessage('Ank must be between 0 and 9.', isError: true);
      _ankNode.requestFocus();
      return;
    }

    if (panna.length != 3 || !_allPannas.contains(panna)) {
      _showMessage('Enter a valid 3-digit panna (e.g., 119).', isError: true);
      _pannaNode.requestFocus();
      return;
    }

    final int? pts = int.tryParse(points);
    final int minBid =
        int.tryParse(_storage.read('minBid')?.toString() ?? '10') ?? 10;
    if (pts == null || pts < minBid || pts > 1000) {
      _showMessage('Points must be between $minBid and 1000.', isError: true);
      _pointsNode.requestFocus();
      return;
    }

    // Optional guard: tentative total vs wallet
    final nextTotal = _getTotalPoints() + pts;
    if (_walletBalance > 0 && nextTotal > _walletBalance) {
      _showMessage(
        'Adding this will exceed your wallet balance.',
        isError: true,
      );
      return;
    }

    setState(() {
      final idx = _bids.indexWhere(
        (b) => b['ank'] == ank && b['panna'] == panna,
      );
      if (idx != -1) {
        final cur = int.tryParse(_bids[idx]['points'] ?? '0') ?? 0;
        _bids[idx]['points'] = (cur + pts).toString();
        _showMessage('Updated: $ank-$panna.');
      } else {
        _bids.add({"ank": ank, "panna": panna, "points": pts.toString()});
        _showMessage('Added: $ank-$panna — $pts pts.');
      }
      _ankController.clear();
      _pannaController.clear();
      _pointsController.clear();
    });

    // After add, keep user in first field for faster entry
    _ankNode.requestFocus();
  }

  void _removeBid(int index) {
    _clearMessage();
    if (_isApiCalling) return;
    if (index < 0 || index >= _bids.length) return;

    setState(() {
      final removed = '${_bids[index]['panna']}-${_bids[index]['ank']}';
      _bids.removeAt(index);
      _showMessage('Removed $removed.');
    });
  }

  // ---------- Confirm & Submit ----------
  void _showConfirmationDialog() {
    _clearMessage();
    if (_isApiCalling) return;

    if (_bids.isEmpty) {
      _showMessage('Please add at least one bid first.', isError: true);
      return;
    }

    // refresh wallet
    final num? wb = num.tryParse(userController.walletBalance.value);
    _walletBalance = wb?.toInt() ?? _walletBalance;

    final totalPoints = _getTotalPoints();
    if (_walletBalance < totalPoints) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    // Dialog mapping: Digits = Panna, Game Type = Half Sangam B, Points = amount
    final dialogBids = _bids
        .map(
          (b) => {
            "digit": b['panna']!, // show pana in digits col
            "pana": "",
            "points": b['points']!,
            "type": "Half Sangam B",
            "sangam": "${b['ank']}-${b['panna']}",
            "jodi": "",
          },
        )
        .toList();

    final when = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.gameName,
        gameDate: when,
        bids: dialogBids,
        totalBids: dialogBids.length,
        totalBidsAmount: totalPoints,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - totalPoints).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          final res = await _placeFinalBids();
          if (!mounted) return;

          if (res['status'] == true) {
            setState(() => _bids.clear());

            final int newBal =
                (res['data']?['wallet_balance'] as num?)?.toInt() ??
                (_walletBalance - totalPoints);

            await _bidService.updateWalletBalance(newBal);
            setState(() => _walletBalance = newBal);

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
                errorMessage:
                    res['msg'] ?? 'Bid submission failed. Please try again.',
              ),
            );
          }
        },
      ),
    );
  }

  Future<Map<String, dynamic>> _placeFinalBids() async {
    if (!mounted) return {'status': false, 'msg': 'Screen not mounted.'};
    setState(() => _isApiCalling = true);

    try {
      if (_accessToken.isEmpty || _registerId.isEmpty) {
        return {
          'status': false,
          'msg': 'Authentication issue — please log in again.',
        };
      }

      // Key format expected by BidService: "ank-panna"
      final Map<String, String> bidAmounts = {};
      for (final b in _bids) {
        bidAmounts['${b['ank']}-${b['panna']}'] = b['points']!;
      }
      if (bidAmounts.isEmpty) {
        return {'status': false, 'msg': 'No valid bids to submit.'};
      }

      final total = _getTotalPoints();

      // 🔴 Half Sangam B => sessionType = CLOSE (A me OPEN, B me CLOSE)
      const selectedSessionType = "CLOSE";

      final result = await _bidService.placeFinalBids(
        gameName: widget.gameName,
        accessToken: _accessToken,
        registerId: _registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: _accountStatus,
        bidAmounts: bidAmounts,
        selectedGameType: selectedSessionType,
        gameId: widget.gameId,
        gameType: widget.gameType,
        totalBidAmount: total,
      );

      // Local fallback update
      if (result['status'] == true) {
        final int newBal =
            (result['data']?['wallet_balance'] as num?)?.toInt() ??
            (_walletBalance - total);
        await _bidService.updateWalletBalance(newBal);
        if (mounted) setState(() => _walletBalance = newBal);
      }

      return result;
    } catch (e) {
      return {'status': false, 'msg': 'Unexpected error: $e'};
    } finally {
      if (mounted) setState(() => _isApiCalling = false);
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.8,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: _brand,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: Colors.white,
              ),
            ),
          ),
        ),
        title: Text(
          widget.screenTitle,
          style: GoogleFonts.poppins(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _walletPill(_walletBalance),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            // Content
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 86),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    _sectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Ank'),
                          const SizedBox(height: 6),
                          _pillField(
                            controller: _ankController,
                            focusNode: _ankNode,
                            hint: 'e.g., 9',
                            maxLen: 1,
                            keyboardType: TextInputType.number,
                            onSubmitted: () =>
                                FocusScope.of(context).requestFocus(_pannaNode),
                          ),
                          const SizedBox(height: 14),
                          _label('Panna'),
                          const SizedBox(height: 6),
                          _pannaAutocomplete(
                            onSelected: (val) {
                              _pannaController.text = val;
                              _pointsNode.requestFocus();
                            },
                          ),
                          const SizedBox(height: 14),
                          _label('Enter Points'),
                          const SizedBox(height: 6),
                          _pillField(
                            controller: _pointsController,
                            focusNode: _pointsNode,
                            hint: 'Enter Amount',
                            maxLen: 4,
                            keyboardType: TextInputType.number,
                            onSubmitted: _addBid,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton(
                              onPressed: _isApiCalling ? null : _addBid,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isApiCalling
                                    ? Colors.grey
                                    : _brand,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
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
                                      'ADD BID',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: .3,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _sectionCard(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Bids Added',
                            style: TextStyle(
                              color: _muted,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_bids.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F6FA),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: Text(
                                'No bids yet. Add some data!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _muted),
                              ),
                            )
                          else ...[
                            _listHeaderRow(),
                            const SizedBox(height: 6),
                            ...List.generate(
                              _bids.length,
                              (i) => _bidRow(_bids[i], i),
                            ),
                          ],
                        ],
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

            // Sticky bottom bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 10,
                      offset: Offset(0, -3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    _miniStat('Bids', '${_bids.length}'),
                    const SizedBox(width: 14),
                    _miniStat('Total', '${_getTotalPoints()}'),
                    const Spacer(),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: (_isApiCalling || _bids.isEmpty)
                            ? null
                            : _showConfirmationDialog,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: (_isApiCalling || _bids.isEmpty)
                              ? Colors.grey
                              : _brand,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                        ),
                        child: _isApiCalling
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Text(
                                'SUBMIT',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: .4,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Styled sub-widgets ----------
  Widget _walletPill(int balance) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFECECEC)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x11000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: Color(0xFFFDECEA),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              size: 14,
              color: _brand,
            ),
          ),
          const SizedBox(width: 6),
          Obx(
            () => Text(
              userController.walletBalance.value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _label(String t) => Text(
    t,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: Colors.black87,
    ),
  );

  InputDecoration _pillDecoration(String hint) => InputDecoration(
    hintText: hint,
    counterText: "",
    hintStyle: const TextStyle(color: Colors.grey),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
    ),
    focusedBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(999)),
      borderSide: BorderSide(color: _brand, width: 2),
    ),
  );

  Widget _pillField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    required int maxLen,
    required TextInputType keyboardType,
    required VoidCallback onSubmitted,
  }) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(maxLen),
        ],
        onSubmitted: (_) => onSubmitted(),
        onTap: _clearMessage,
        enabled: !_isApiCalling,
        cursorColor: _brand,
        decoration: _pillDecoration(hint),
      ),
    );
  }

  // BUGFIX: RawAutocomplete with external controller + focus node (no resync in builder)
  Widget _pannaAutocomplete({required void Function(String) onSelected}) {
    return SizedBox(
      height: 44,
      child: RawAutocomplete<String>(
        textEditingController: _pannaController,
        focusNode: _pannaNode,
        optionsBuilder: (TextEditingValue value) {
          final q = value.text;
          if (q.isEmpty) return const Iterable<String>.empty();
          return _allPannas.where((s) => s.startsWith(q));
        },
        fieldViewBuilder: (context, tec, node, onFieldSubmitted) {
          return TextField(
            controller: tec,
            focusNode: node,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            onSubmitted: (_) => _pointsNode.requestFocus(),
            onTap: _clearMessage,
            enabled: !_isApiCalling,
            cursorColor: _brand,
            decoration: _pillDecoration('e.g., 119').copyWith(
              suffixIcon: Container(
                margin: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: _brand,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          );
        },
        optionsViewBuilder: (context, onOptSelected, options) {
          final list = options.toList(growable: false);
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: 220,
                  minWidth: 160,
                ),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: list.length,
                  itemBuilder: (_, i) => ListTile(
                    dense: true,
                    title: Text(
                      list[i],
                      style: GoogleFonts.poppins(fontSize: 14),
                    ),
                    onTap: () {
                      onOptSelected(list[i]);
                      onSelected(list[i]);
                    },
                  ),
                ),
              ),
            ),
          );
        },
        onSelected: onSelected,
      ),
    );
  }

  Widget _listHeaderRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              'Panna - Ank',
              style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Points',
              style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Game Type',
              style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  Widget _bidRow(Map<String, String> bid, int index) {
    final label = '${bid['panna'] ?? ''} - ${bid['ank'] ?? ''}';
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              bid['points'] ?? '',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          const Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _TypePill(text: 'HALF SANGAM B'),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
            onPressed: _isApiCalling ? null : () => _removeBid(index),
            splashRadius: 22,
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String k, String v) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            k,
            style: TextStyle(
              color: _muted,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            v,
            style: const TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  final String text;
  const _TypePill({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _HalfSangamBBoardScreenState._brand.withOpacity(.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _HalfSangamBBoardScreenState._brand.withOpacity(.25),
        ),
      ),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          color: _HalfSangamBBoardScreenState._brand,
          fontWeight: FontWeight.w800,
          letterSpacing: .2,
        ),
      ),
    );
  }
}

// // lib/screens/half_sangam_b_board_screen.dart
// import 'dart:async';
// import 'dart:developer';
//
// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:get/get.dart';
// import 'package:get_storage/get_storage.dart';
// import 'package:google_fonts/google_fonts.dart';
// import 'package:intl/intl.dart';
//
// import '../../BidService.dart';
// import '../../Helper/UserController.dart';
// import '../../components/AnimatedMessageBar.dart';
// import '../../components/BidConfirmationDialog.dart';
// import '../../components/BidFailureDialog.dart';
// import '../../components/BidSuccessDialog.dart';
//
// class HalfSangamBBoardScreen extends StatefulWidget {
//   final String screenTitle; // e.g., "SRIDEVI NIGHT, HALF SANGAM"
//   final String gameType; // "halfSangamB"
//   final int gameId;
//   final String gameName; // e.g., "SRIDEVI NIGHT"
//
//   const HalfSangamBBoardScreen({
//     Key? key,
//     required this.screenTitle,
//     required this.gameType,
//     required this.gameId,
//     required this.gameName,
//   }) : super(key: key);
//
//   @override
//   State<HalfSangamBBoardScreen> createState() => _HalfSangamBBoardScreenState();
// }
//
// class _HalfSangamBBoardScreenState extends State<HalfSangamBBoardScreen> {
//   // ---------- THEME ----------
//   static const Color _bg = Color(0xFFF6F7FB);
//   static const Color _brand = Color(0xFFD24A45); // same as updated screens
//   static const Color _muted = Color(0xFF8B8F97);
//   static const Color _border = Color(0xFFE8EAF0);
//   final double _radius = 14;
//
//   // ---------- Controllers & Focus (BUGFIX: dedicated, stable) ----------
//   final TextEditingController _ankController = TextEditingController();
//   final TextEditingController _pannaController = TextEditingController();
//   final TextEditingController _pointsController = TextEditingController();
//
//   final FocusNode _ankNode = FocusNode();
//   final FocusNode _pannaNode = FocusNode();
//   final FocusNode _pointsNode = FocusNode();
//
//   // ---------- Local State ----------
//   final List<Map<String, String>> _bids = []; // {ank, panna, points}
//   final GetStorage _storage = GetStorage();
//   late final BidService _bidService;
//
//   String _accessToken = '';
//   String _registerId = '';
//   bool _accountStatus = false;
//   int _walletBalance = 0;
//
//   bool _isApiCalling = false;
//
//   static const String _deviceId = 'test_device_id_flutter';
//   static const String _deviceName = 'test_device_name_flutter';
//
//   String? _messageToShow;
//   bool _isErrorForMessage = false;
//   Key _messageBarKey = UniqueKey();
//   Timer? _messageDismissTimer;
//
//   // Sorted Paana list (for autocomplete)
//   static const List<String> _allPannas = [
//     "100",
//     "110",
//     "111",
//     "112",
//     "113",
//     "114",
//     "115",
//     "116",
//     "117",
//     "118",
//     "119",
//     "122",
//     "222",
//     "133",
//     "333",
//     "144",
//     "444",
//     "155",
//     "555",
//     "166",
//     "666",
//     "177",
//     "777",
//     "188",
//     "888",
//     "199",
//     "999",
//     "200",
//     "220",
//     "223",
//     "224",
//     "225",
//     "226",
//     "227",
//     "228",
//     "229",
//     "233",
//     "244",
//     "255",
//     "266",
//     "277",
//     "288",
//     "299",
//     "300",
//     "330",
//     "334",
//     "335",
//     "336",
//     "337",
//     "338",
//     "339",
//     "344",
//     "355",
//     "366",
//     "377",
//     "388",
//     "399",
//     "400",
//     "440",
//     "445",
//     "446",
//     "447",
//     "448",
//     "449",
//     "455",
//     "466",
//     "477",
//     "488",
//     "499",
//     "500",
//     "550",
//     "556",
//     "557",
//     "558",
//     "559",
//     "566",
//     "577",
//     "588",
//     "599",
//     "600",
//     "660",
//     "667",
//     "668",
//     "669",
//     "677",
//     "688",
//     "699",
//     "700",
//     "770",
//     "778",
//     "779",
//     "788",
//     "799",
//     "800",
//     "880",
//     "889",
//     "899",
//     "900",
//     "990",
//   ];
//
//   final UserController userController = Get.isRegistered<UserController>()
//       ? Get.find<UserController>()
//       : Get.put(UserController());
//
//   // ---------- Lifecycle ----------
//   @override
//   void initState() {
//     super.initState();
//     log('HalfSangamB: initState');
//     _bidService = BidService(_storage);
//     _loadInitialData();
//     _setupStorageListeners();
//   }
//
//   @override
//   void dispose() {
//     log('HalfSangamB: dispose');
//     _ankController.dispose();
//     _pannaController.dispose();
//     _pointsController.dispose();
//     _ankNode.dispose();
//     _pannaNode.dispose();
//     _pointsNode.dispose();
//     _messageDismissTimer?.cancel();
//     super.dispose();
//   }
//
//   // ---------- Init ----------
//   Future<void> _loadInitialData() async {
//     _accessToken = _storage.read('accessToken') ?? '';
//     _registerId = _storage.read('registerId') ?? '';
//     _accountStatus = userController.accountStatus.value;
//
//     final num? bal = num.tryParse(userController.walletBalance.value);
//     _walletBalance = bal?.toInt() ?? 0;
//     if (mounted) setState(() {});
//   }
//
//   void _setupStorageListeners() {
//     _storage.listenKey('accessToken', (v) {
//       if (mounted) setState(() => _accessToken = (v ?? '').toString());
//     });
//     _storage.listenKey('registerId', (v) {
//       if (mounted) setState(() => _registerId = (v ?? '').toString());
//     });
//     _storage.listenKey('accountStatus', (v) {
//       if (mounted) setState(() => _accountStatus = v == true);
//     });
//     _storage.listenKey('walletBalance', (v) {
//       if (!mounted) return;
//       int parsed;
//       if (v is int)
//         parsed = v;
//       else if (v is num)
//         parsed = v.toInt();
//       else
//         parsed = int.tryParse(v?.toString() ?? '0') ?? 0;
//       setState(() => _walletBalance = parsed);
//     });
//   }
//
//   // ---------- Message bar ----------
//   void _showMessage(String message, {bool isError = false}) {
//     _messageDismissTimer?.cancel();
//     if (!mounted) return;
//     setState(() {
//       _messageToShow = message;
//       _isErrorForMessage = isError;
//       _messageBarKey = UniqueKey();
//     });
//     _messageDismissTimer = Timer(const Duration(seconds: 3), _clearMessage);
//   }
//
//   void _clearMessage() {
//     if (!mounted) return;
//     setState(() => _messageToShow = null);
//   }
//
//   // ---------- Helpers ----------
//   int _getTotalPoints() =>
//       _bids.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));
//
//   // ---------- Add / Remove ----------
//   void _addBid() {
//     _clearMessage();
//     if (_isApiCalling) return;
//
//     final ank = _ankController.text.trim();
//     final panna = _pannaController.text.trim();
//     final points = _pointsController.text.trim();
//
//     if (ank.length != 1 || int.tryParse(ank) == null) {
//       _showMessage('Ank 1 digit ka do (0–9).', isError: true);
//       _ankNode.requestFocus();
//       return;
//     }
//     final ankVal = int.parse(ank);
//     if (ankVal < 0 || ankVal > 9) {
//       _showMessage('Ank 0 se 9 ke beech do.', isError: true);
//       _ankNode.requestFocus();
//       return;
//     }
//
//     if (panna.length != 3 || !_allPannas.contains(panna)) {
//       _showMessage('Valid 3-digit Panna do (e.g. 119).', isError: true);
//       _pannaNode.requestFocus();
//       return;
//     }
//
//     final int? pts = int.tryParse(points);
//     final int minBid =
//         int.tryParse(_storage.read('minBid')?.toString() ?? '10') ?? 10;
//     if (pts == null || pts < minBid || pts > 1000) {
//       _showMessage('Points $minBid se 1000 ke beech do.', isError: true);
//       _pointsNode.requestFocus();
//       return;
//     }
//
//     // Optional guard: tentative total vs wallet
//     final nextTotal = _getTotalPoints() + pts;
//     if (_walletBalance > 0 && nextTotal > _walletBalance) {
//       _showMessage(
//         'Itna add karne se total wallet se zyada ho jayega.',
//         isError: true,
//       );
//       return;
//     }
//
//     setState(() {
//       final idx = _bids.indexWhere(
//         (b) => b['ank'] == ank && b['panna'] == panna,
//       );
//       if (idx != -1) {
//         final cur = int.tryParse(_bids[idx]['points'] ?? '0') ?? 0;
//         _bids[idx]['points'] = (cur + pts).toString();
//         _showMessage('Updated: $ank-$panna.');
//       } else {
//         _bids.add({"ank": ank, "panna": panna, "points": pts.toString()});
//         _showMessage('Added: $ank-$panna — $pts pts.');
//       }
//       _ankController.clear();
//       _pannaController.clear();
//       _pointsController.clear();
//     });
//
//     // After add, keep user in first field for faster entry
//     _ankNode.requestFocus();
//   }
//
//   void _removeBid(int index) {
//     _clearMessage();
//     if (_isApiCalling) return;
//     if (index < 0 || index >= _bids.length) return;
//
//     setState(() {
//       final removed = '${_bids[index]['panna']}-${_bids[index]['ank']}';
//       _bids.removeAt(index);
//       _showMessage('Removed $removed.');
//     });
//   }
//
//   // ---------- Confirm & Submit ----------
//   void _showConfirmationDialog() {
//     _clearMessage();
//     if (_isApiCalling) return;
//
//     if (_bids.isEmpty) {
//       _showMessage('Pehle kam se kam 1 bid add karo.', isError: true);
//       return;
//     }
//
//     // refresh wallet
//     final num? wb = num.tryParse(userController.walletBalance.value);
//     _walletBalance = wb?.toInt() ?? _walletBalance;
//
//     final totalPoints = _getTotalPoints();
//     if (_walletBalance < totalPoints) {
//       _showMessage('Wallet balance kam hai.', isError: true);
//       return;
//     }
//
//     // Dialog mapping: Digits = Panna, Game Type = Half Sangam B, Points = amount
//     final dialogBids = _bids
//         .map(
//           (b) => {
//             "digit": b['panna']!, // show pana in digits col
//             "pana": "",
//             "points": b['points']!,
//             "type": "Half Sangam B",
//             "sangam": "${b['ank']}-${b['panna']}",
//             "jodi": "",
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
//         gameTitle: widget.gameName,
//         gameDate: when,
//         bids: dialogBids,
//         totalBids: dialogBids.length,
//         totalBidsAmount: totalPoints,
//         walletBalanceBeforeDeduction: _walletBalance,
//         walletBalanceAfterDeduction: (_walletBalance - totalPoints).toString(),
//         gameId: widget.gameId.toString(),
//         gameType: widget.gameType,
//         onConfirm: () async {
//           final res = await _placeFinalBids();
//           if (!mounted) return;
//
//           if (res['status'] == true) {
//             setState(() => _bids.clear());
//
//             final int newBal =
//                 (res['data']?['wallet_balance'] as num?)?.toInt() ??
//                 (_walletBalance - totalPoints);
//
//             await _bidService.updateWalletBalance(newBal);
//             setState(() => _walletBalance = newBal);
//
//             await showDialog(
//               context: context,
//               barrierDismissible: false,
//               builder: (_) => const BidSuccessDialog(),
//             );
//           } else {
//             await showDialog(
//               context: context,
//               barrierDismissible: false,
//               builder: (_) => BidFailureDialog(
//                 errorMessage:
//                     res['msg'] ?? 'Bid submission failed. Please try again.',
//               ),
//             );
//           }
//         },
//       ),
//     );
//   }
//
//   Future<Map<String, dynamic>> _placeFinalBids() async {
//     if (!mounted) return {'status': false, 'msg': 'Screen not mounted.'};
//     setState(() => _isApiCalling = true);
//
//     try {
//       if (_accessToken.isEmpty || _registerId.isEmpty) {
//         return {'status': false, 'msg': 'Auth issue — login dobara karo.'};
//       }
//
//       // Key format expected by BidService: "ank-panna"
//       final Map<String, String> bidAmounts = {};
//       for (final b in _bids) {
//         bidAmounts['${b['ank']}-${b['panna']}'] = b['points']!;
//       }
//       if (bidAmounts.isEmpty) {
//         return {'status': false, 'msg': 'No valid bids to submit.'};
//       }
//
//       final total = _getTotalPoints();
//
//       // 🔴 Half Sangam B => sessionType = CLOSE (A me OPEN, B me CLOSE)
//       const selectedSessionType = "CLOSE";
//
//       final result = await _bidService.placeFinalBids(
//         gameName: widget.gameName,
//         accessToken: _accessToken,
//         registerId: _registerId,
//         deviceId: _deviceId,
//         deviceName: _deviceName,
//         accountStatus: _accountStatus,
//         bidAmounts: bidAmounts,
//         selectedGameType: selectedSessionType,
//         gameId: widget.gameId,
//         gameType: widget.gameType,
//         totalBidAmount: total,
//       );
//
//       // Local fallback update
//       if (result['status'] == true) {
//         final int newBal =
//             (result['data']?['wallet_balance'] as num?)?.toInt() ??
//             (_walletBalance - total);
//         await _bidService.updateWalletBalance(newBal);
//         if (mounted) setState(() => _walletBalance = newBal);
//       }
//
//       return result;
//     } catch (e) {
//       return {'status': false, 'msg': 'Unexpected error: $e'};
//     } finally {
//       if (mounted) setState(() => _isApiCalling = false);
//     }
//   }
//
//   // ---------- UI ----------
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: _bg,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0.8,
//         leadingWidth: 56,
//         leading: Padding(
//           padding: const EdgeInsets.only(left: 12),
//           child: InkWell(
//             borderRadius: BorderRadius.circular(24),
//             onTap: () => Navigator.pop(context),
//             child: Container(
//               width: 36,
//               height: 36,
//               decoration: const BoxDecoration(
//                 color: _brand,
//                 shape: BoxShape.circle,
//               ),
//               child: const Icon(
//                 Icons.arrow_back_ios_new_rounded,
//                 size: 18,
//                 color: Colors.white,
//               ),
//             ),
//           ),
//         ),
//         title: Text(
//           widget.screenTitle,
//           style: GoogleFonts.poppins(
//             color: Colors.black,
//             fontSize: 16,
//             fontWeight: FontWeight.w700,
//           ),
//         ),
//         actions: [
//           Padding(
//             padding: const EdgeInsets.only(right: 12),
//             child: _walletPill(_walletBalance),
//           ),
//         ],
//       ),
//       body: SafeArea(
//         child: Stack(
//           children: [
//             // Content
//             Padding(
//               padding: const EdgeInsets.fromLTRB(16, 14, 16, 86),
//               child: SingleChildScrollView(
//                 physics: const BouncingScrollPhysics(),
//                 child: Column(
//                   children: [
//                     _sectionCard(
//                       child: Column(
//                         crossAxisAlignment: CrossAxisAlignment.start,
//                         children: [
//                           _label('Ank'),
//                           const SizedBox(height: 6),
//                           _pillField(
//                             controller: _ankController,
//                             focusNode: _ankNode,
//                             hint: 'e.g., 9',
//                             maxLen: 1,
//                             keyboardType: TextInputType.number,
//                             onSubmitted: () =>
//                                 FocusScope.of(context).requestFocus(_pannaNode),
//                           ),
//                           const SizedBox(height: 14),
//                           _label('Panna'),
//                           const SizedBox(height: 6),
//                           _pannaAutocomplete(
//                             onSelected: (val) {
//                               _pannaController.text = val;
//                               _pointsNode.requestFocus();
//                             },
//                           ),
//                           const SizedBox(height: 14),
//                           _label('Enter Points'),
//                           const SizedBox(height: 6),
//                           _pillField(
//                             controller: _pointsController,
//                             focusNode: _pointsNode,
//                             hint: 'Enter Amount',
//                             maxLen: 4,
//                             keyboardType: TextInputType.number,
//                             onSubmitted: _addBid,
//                           ),
//                           const SizedBox(height: 16),
//                           SizedBox(
//                             width: double.infinity,
//                             height: 46,
//                             child: ElevatedButton(
//                               onPressed: _isApiCalling ? null : _addBid,
//                               style: ElevatedButton.styleFrom(
//                                 backgroundColor: _isApiCalling
//                                     ? Colors.grey
//                                     : _brand,
//                                 foregroundColor: Colors.white,
//                                 elevation: 0,
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(10),
//                                 ),
//                               ),
//                               child: _isApiCalling
//                                   ? const SizedBox(
//                                       width: 20,
//                                       height: 20,
//                                       child: CircularProgressIndicator(
//                                         strokeWidth: 2,
//                                         valueColor: AlwaysStoppedAnimation(
//                                           Colors.white,
//                                         ),
//                                       ),
//                                     )
//                                   : const Text(
//                                       'ADD BID',
//                                       style: TextStyle(
//                                         fontWeight: FontWeight.w700,
//                                         letterSpacing: .3,
//                                       ),
//                                     ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ),
//                     const SizedBox(height: 16),
//                     _sectionCard(
//                       padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
//                       child: Column(
//                         crossAxisAlignment: CrossAxisAlignment.stretch,
//                         children: [
//                           Text(
//                             'Bids Added',
//                             style: TextStyle(
//                               color: _muted,
//                               fontWeight: FontWeight.w700,
//                               fontSize: 13,
//                             ),
//                           ),
//                           const SizedBox(height: 10),
//                           if (_bids.isEmpty)
//                             Container(
//                               padding: const EdgeInsets.all(14),
//                               decoration: BoxDecoration(
//                                 color: const Color(0xFFF5F6FA),
//                                 borderRadius: BorderRadius.circular(12),
//                                 border: Border.all(color: _border),
//                               ),
//                               child: Text(
//                                 'No bids yet. Add some data!',
//                                 textAlign: TextAlign.center,
//                                 style: TextStyle(color: _muted),
//                               ),
//                             )
//                           else ...[
//                             _listHeaderRow(),
//                             const SizedBox(height: 6),
//                             ...List.generate(
//                               _bids.length,
//                               (i) => _bidRow(_bids[i], i),
//                             ),
//                           ],
//                         ],
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//
//             // Toast/Message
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
//
//             // Sticky bottom bar
//             Positioned(
//               left: 0,
//               right: 0,
//               bottom: 0,
//               child: Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 16,
//                   vertical: 12,
//                 ),
//                 decoration: const BoxDecoration(
//                   color: Colors.white,
//                   boxShadow: [
//                     BoxShadow(
//                       color: Color(0x14000000),
//                       blurRadius: 10,
//                       offset: Offset(0, -3),
//                     ),
//                   ],
//                 ),
//                 child: Row(
//                   children: [
//                     _miniStat('Bids', '${_bids.length}'),
//                     const SizedBox(width: 14),
//                     _miniStat('Total', '${_getTotalPoints()}'),
//                     const Spacer(),
//                     SizedBox(
//                       height: 44,
//                       child: ElevatedButton(
//                         onPressed: (_isApiCalling || _bids.isEmpty)
//                             ? null
//                             : _showConfirmationDialog,
//                         style: ElevatedButton.styleFrom(
//                           backgroundColor: (_isApiCalling || _bids.isEmpty)
//                               ? Colors.grey
//                               : _brand,
//                           foregroundColor: Colors.white,
//                           elevation: 0,
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(10),
//                           ),
//                           padding: const EdgeInsets.symmetric(horizontal: 22),
//                         ),
//                         child: _isApiCalling
//                             ? const SizedBox(
//                                 width: 20,
//                                 height: 20,
//                                 child: CircularProgressIndicator(
//                                   strokeWidth: 2,
//                                   valueColor: AlwaysStoppedAnimation<Color>(
//                                     Colors.white,
//                                   ),
//                                 ),
//                               )
//                             : const Text(
//                                 'SUBMIT',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w700,
//                                   letterSpacing: .4,
//                                 ),
//                               ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
//
//   // ---------- Styled sub-widgets ----------
//   Widget _walletPill(int balance) {
//     return Container(
//       height: 36,
//       padding: const EdgeInsets.symmetric(horizontal: 12),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(999),
//         border: Border.all(color: const Color(0xFFECECEC)),
//         boxShadow: const [
//           BoxShadow(
//             color: Color(0x11000000),
//             blurRadius: 6,
//             offset: Offset(0, 2),
//           ),
//         ],
//       ),
//       child: Row(
//         children: [
//           Container(
//             width: 24,
//             height: 24,
//             decoration: const BoxDecoration(
//               color: Color(0xFFFDECEA),
//               shape: BoxShape.circle,
//             ),
//             child: const Icon(
//               Icons.account_balance_wallet_rounded,
//               size: 14,
//               color: _brand,
//             ),
//           ),
//           const SizedBox(width: 6),
//           Obx(
//             () => Text(
//               userController.walletBalance.value,
//               style: const TextStyle(fontWeight: FontWeight.w700),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _sectionCard({required Widget child, EdgeInsets? padding}) {
//     return Container(
//       width: double.infinity,
//       padding: padding ?? const EdgeInsets.all(12),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(_radius),
//         border: Border.all(color: _border),
//         boxShadow: const [
//           BoxShadow(
//             color: Color(0x14000000),
//             blurRadius: 10,
//             offset: Offset(0, 4),
//           ),
//         ],
//       ),
//       child: child,
//     );
//   }
//
//   Widget _label(String t) => Text(
//     t,
//     style: const TextStyle(
//       fontSize: 13,
//       fontWeight: FontWeight.w700,
//       color: Colors.black87,
//     ),
//   );
//
//   InputDecoration _pillDecoration(String hint) => InputDecoration(
//     hintText: hint,
//     counterText: "",
//     hintStyle: const TextStyle(color: Colors.grey),
//     contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
//     filled: true,
//     fillColor: Colors.white,
//     border: OutlineInputBorder(
//       borderRadius: BorderRadius.circular(999),
//       borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
//     ),
//     enabledBorder: OutlineInputBorder(
//       borderRadius: BorderRadius.circular(999),
//       borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
//     ),
//     focusedBorder: const OutlineInputBorder(
//       borderRadius: BorderRadius.all(Radius.circular(999)),
//       borderSide: BorderSide(color: _brand, width: 2),
//     ),
//   );
//
//   Widget _pillField({
//     required TextEditingController controller,
//     required FocusNode focusNode,
//     required String hint,
//     required int maxLen,
//     required TextInputType keyboardType,
//     required VoidCallback onSubmitted,
//   }) {
//     return SizedBox(
//       height: 44,
//       child: TextField(
//         controller: controller,
//         focusNode: focusNode,
//         keyboardType: keyboardType,
//         textInputAction: TextInputAction.next,
//         inputFormatters: [
//           FilteringTextInputFormatter.digitsOnly,
//           LengthLimitingTextInputFormatter(maxLen),
//         ],
//         onSubmitted: (_) => onSubmitted(),
//         onTap: _clearMessage,
//         enabled: !_isApiCalling,
//         cursorColor: _brand,
//         decoration: _pillDecoration(hint),
//       ),
//     );
//   }
//
//   // BUGFIX: RawAutocomplete with external controller + focus node (no resync in builder)
//   Widget _pannaAutocomplete({required void Function(String) onSelected}) {
//     return SizedBox(
//       height: 44,
//       child: RawAutocomplete<String>(
//         textEditingController: _pannaController,
//         focusNode: _pannaNode,
//         optionsBuilder: (TextEditingValue value) {
//           final q = value.text;
//           if (q.isEmpty) return const Iterable<String>.empty();
//           return _allPannas.where((s) => s.startsWith(q));
//         },
//         fieldViewBuilder: (context, tec, node, onFieldSubmitted) {
//           return TextField(
//             controller: tec,
//             focusNode: node,
//             keyboardType: TextInputType.number,
//             textInputAction: TextInputAction.next,
//             inputFormatters: [
//               FilteringTextInputFormatter.digitsOnly,
//               LengthLimitingTextInputFormatter(3),
//             ],
//             onSubmitted: (_) => _pointsNode.requestFocus(),
//             onTap: _clearMessage,
//             enabled: !_isApiCalling,
//             cursorColor: _brand,
//             decoration: _pillDecoration('e.g., 119').copyWith(
//               suffixIcon: Container(
//                 margin: const EdgeInsets.all(8),
//                 decoration: const BoxDecoration(
//                   color: _brand,
//                   shape: BoxShape.circle,
//                 ),
//                 child: const Icon(
//                   Icons.arrow_forward,
//                   color: Colors.white,
//                   size: 16,
//                 ),
//               ),
//             ),
//           );
//         },
//         optionsViewBuilder: (context, onOptSelected, options) {
//           final list = options.toList(growable: false);
//           return Align(
//             alignment: Alignment.topLeft,
//             child: Material(
//               elevation: 6,
//               borderRadius: BorderRadius.circular(12),
//               child: ConstrainedBox(
//                 constraints: const BoxConstraints(
//                   maxHeight: 220,
//                   minWidth: 160,
//                 ),
//                 child: ListView.builder(
//                   padding: EdgeInsets.zero,
//                   itemCount: list.length,
//                   itemBuilder: (_, i) => ListTile(
//                     dense: true,
//                     title: Text(
//                       list[i],
//                       style: GoogleFonts.poppins(fontSize: 14),
//                     ),
//                     onTap: () {
//                       onOptSelected(list[i]);
//                       onSelected(list[i]);
//                     },
//                   ),
//                 ),
//               ),
//             ),
//           );
//         },
//         onSelected: onSelected,
//       ),
//     );
//   }
//
//   Widget _listHeaderRow() {
//     return Padding(
//       padding: const EdgeInsets.symmetric(horizontal: 4),
//       child: Row(
//         children: [
//           Expanded(
//             flex: 3,
//             child: Text(
//               'Panna - Ank',
//               style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
//             ),
//           ),
//           Expanded(
//             flex: 2,
//             child: Text(
//               'Points',
//               style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
//             ),
//           ),
//           Expanded(
//             flex: 2,
//             child: Text(
//               'Game Type',
//               style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
//             ),
//           ),
//           const SizedBox(width: 36),
//         ],
//       ),
//     );
//   }
//
//   Widget _bidRow(Map<String, String> bid, int index) {
//     final label = '${bid['panna'] ?? ''} - ${bid['ank'] ?? ''}';
//     return Container(
//       margin: const EdgeInsets.symmetric(vertical: 6),
//       padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(12),
//         border: Border.all(color: _border),
//       ),
//       child: Row(
//         children: [
//           Expanded(
//             flex: 3,
//             child: Text(
//               label,
//               style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
//             ),
//           ),
//           Expanded(
//             flex: 2,
//             child: Text(
//               bid['points'] ?? '',
//               style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
//             ),
//           ),
//           const Expanded(
//             flex: 2,
//             child: Align(
//               alignment: Alignment.centerLeft,
//               child: _TypePill(text: 'HALF SANGAM B'),
//             ),
//           ),
//           IconButton(
//             icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
//             onPressed: _isApiCalling ? null : () => _removeBid(index),
//             splashRadius: 22,
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _miniStat(String k, String v) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
//       decoration: BoxDecoration(
//         color: const Color(0xFFF5F6FA),
//         borderRadius: BorderRadius.circular(10),
//         border: Border.all(color: _border),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             k,
//             style: TextStyle(
//               color: _muted,
//               fontWeight: FontWeight.w600,
//               fontSize: 12.5,
//             ),
//           ),
//           const SizedBox(height: 2),
//           Text(
//             v,
//             style: const TextStyle(
//               color: Colors.black87,
//               fontWeight: FontWeight.w800,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _TypePill extends StatelessWidget {
//   final String text;
//   const _TypePill({required this.text});
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//       decoration: BoxDecoration(
//         color: _HalfSangamBBoardScreenState._brand.withOpacity(.08),
//         borderRadius: BorderRadius.circular(999),
//         border: Border.all(
//           color: _HalfSangamBBoardScreenState._brand.withOpacity(.25),
//         ),
//       ),
//       child: Text(
//         text.toUpperCase(),
//         style: const TextStyle(
//           fontSize: 12,
//           color: _HalfSangamBBoardScreenState._brand,
//           fontWeight: FontWeight.w800,
//           letterSpacing: .2,
//         ),
//       ),
//     );
//   }
// }
