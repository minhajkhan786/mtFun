// imports
import 'dart:async';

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
import '../../ulits/ColorsR.dart';

class JodiBulkScreen extends StatefulWidget {
  final String screenTitle;
  final String gameType;
  final int gameId;
  final String gameName;

  const JodiBulkScreen({
    Key? key,
    required this.screenTitle,
    required this.gameType,
    required this.gameId,
    required this.gameName,
  }) : super(key: key);

  @override
  State<JodiBulkScreen> createState() => _JodiBulkScreenState();
}

class _JodiBulkScreenState extends State<JodiBulkScreen> {
  // THEME
  static const Color _surface = Color(0xFFF7F8FA);
  static const Color _softGrey = Color(0xFF8B8F97);
  final Color _brand = ColorsR.appColorRed;

  final TextEditingController _pointsController = TextEditingController();
  final TextEditingController _jodiDigitController = TextEditingController();
  final GetStorage storage = GetStorage();
  late final BidService _bidService;

  final List<Map<String, String>> _bids = [];
  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;
  int _walletBalance = 0;

  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;
  bool _isSubmitting = false;

  final UserController userController = Get.put(UserController());
  final String _deviceId = 'test_device';
  final String _deviceName = 'test_device';

  @override
  void initState() {
    super.initState();
    _bidService = BidService(storage);
    final wb = double.tryParse(userController.walletBalance.value) ?? 0;
    _walletBalance = wb.toInt();
    _loadInitialData();
  }

  @override
  void dispose() {
    _pointsController.dispose();
    _jodiDigitController.dispose();
    _messageDismissTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    _accessToken = storage.read('accessToken') ?? '';
    _registerId = storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;
  }

  // ---------- message helpers ----------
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
    if (mounted) setState(() => _messageToShow = null);
  }

  // ---------- logic ----------
  void _addBidAutomatically() {
    _clearMessage();
    if (_isSubmitting) {
      _showMessage('Please wait, submission in progress.', isError: true);
      return;
    }

    final digit = _jodiDigitController.text.trim();
    final points = _pointsController.text.trim();

    if (digit.length != 2 || int.tryParse(digit) == null) {
      _showMessage('Jodi must be exactly 2 digits (00-99).', isError: true);
      return;
    }
    final d = int.parse(digit);
    if (d < 0 || d > 99) {
      _showMessage('Jodi must be between 00 and 99.', isError: true);
      return;
    }
    final p = int.tryParse(points);
    if (p == null || p < 10 || p > 10000) {
      _showMessage('Points must be between 10 and 10000.', isError: true);
      return;
    }

    final currentTotal = _getTotalPoints();
    bool exists = false;
    int oldPoints = 0;
    for (final b in _bids) {
      if (b['digit'] == digit && b['gameType'] == widget.gameType) {
        exists = true;
        oldPoints = int.tryParse(b['points'] ?? '0') ?? 0;
        break;
      }
    }

    final totalAfter = currentTotal - oldPoints + p;
    if (totalAfter > _walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    if (!exists) {
      setState(() {
        _bids.add({
          "digit": digit,
          "points": points,
          "gameType": widget.gameType,
          "type": "Jodi",
        });
        _jodiDigitController.clear();
      });
      _showMessage('Jodi $digit • $points added.');
    } else {
      setState(() {
        for (var i = 0; i < _bids.length; i++) {
          if (_bids[i]['digit'] == digit &&
              _bids[i]['gameType'] == widget.gameType) {
            _bids[i]['points'] = points;
            break;
          }
        }
        _jodiDigitController.clear();
      });
      _showMessage('Jodi $digit updated to $points.');
    }
  }

  void _removeBid(int index) {
    if (_isSubmitting) {
      _showMessage('Cannot remove during submission.', isError: true);
      return;
    }
    final removed = _bids[index]['digit'];
    setState(() => _bids.removeAt(index));
    _showMessage('Jodi $removed removed.');
  }

  void _showConfirmationDialog() {
    _clearMessage();
    if (_bids.isEmpty) {
      _showMessage('Please add at least one bid.', isError: true);
      return;
    }
    final total = _getTotalPoints();
    if (total > _walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final date = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: "${widget.gameName} - ${widget.gameType}",
        gameDate: date,
        bids: _bids
            .map(
              (b) => {
                "digit": b['digit']!,
                "points": b['points']!,
                "type": b['type']!, // used for chip
              },
            )
            .toList(),
        totalBids: _bids.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          _showMessage('Submitting your bids...');
          await _placeFinalBids();
        },
      ),
    );
  }

  Future<void> _placeFinalBids() async {
    if (!mounted) return;
    setState(() => _isSubmitting = true);

    try {
      final result = await _bidService.placeFinalBids(
        gameName: widget.gameName,
        accessToken: _accessToken,
        registerId: _registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: _accountStatus,
        bidAmounts: {for (final b in _bids) b['digit']!: b['points']!},
        selectedGameType: "OPEN",
        gameId: widget.gameId,
        gameType: widget.gameType,
        totalBidAmount: _getTotalPoints(),
      );

      if (!mounted) return;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => result['status'] == true
            ? const BidSuccessDialog()
            : BidFailureDialog(
                errorMessage: result['msg'] ?? "An unknown error occurred.",
              ),
      );

      if (result['status'] == true) {
        final deducted = _getTotalPoints();
        final newBal = _walletBalance - deducted;
        setState(() {
          _walletBalance = newBal;
          _bids.clear();
          _pointsController.clear();
          _jodiDigitController.clear();
        });
        await _bidService.updateWalletBalance(newBal);
        _showMessage('Bids submitted successfully!');
      } else {
        _showMessage(
          result['msg'] ?? "Bid failed. Please try again.",
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showMessage('Unexpected error: $e', isError: true);
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            BidFailureDialog(errorMessage: 'Network/Unexpected issue: $e'),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  int _getTotalPoints() => _bids.fold(
    0,
    (sum, item) => sum + (int.tryParse(item['points'] ?? '0') ?? 0),
  );

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leadingWidth: 50,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: _brand, shape: BoxShape.circle),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: Colors.white,
              ),
            ),
          ),
        ),
        titleSpacing: 5,
        title: Text(
          widget.screenTitle,
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 16,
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
            // main content (leave space for sticky bottom bar)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 86),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    _sectionCard(
                      child: Column(
                        children: [
                          _row("Enter Points", _amountField()),
                          const SizedBox(height: 12),
                          _row("Enter Jodi Digit", _jodiField()),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'Tip: Type 2 digits to auto-add/update.',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: _softGrey,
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
                            style: GoogleFonts.poppins(
                              color: _softGrey,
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
                                border: Border.all(
                                  color: const Color(0xFFE8EAF0),
                                ),
                              ),
                              child: Text(
                                'No bids placed.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(color: _softGrey),
                              ),
                            )
                          else
                            Column(
                              children: [
                                _listHeaderRow(),
                                const SizedBox(height: 6),
                                ...List.generate(
                                  _bids.length,
                                  (i) => _bidRow(_bids[i], i),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // message bar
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

            // sticky bottom bar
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
                    _miniStat('Points', '${_getTotalPoints()}'),
                    const Spacer(),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _isSubmitting || _bids.isEmpty
                            ? null
                            : _showConfirmationDialog,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isSubmitting || _bids.isEmpty
                              ? Colors.grey
                              : _brand,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                        ),
                        child: _isSubmitting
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
                            : Text(
                                'SUBMIT',
                                style: GoogleFonts.poppins(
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

  // ---------- sub-widgets ----------

  Widget _walletPill(int balance) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        final dbl =
            double.tryParse(userController.walletBalance.value) ??
            balance.toDouble();
        setState(() => _walletBalance = dbl.toInt());
      },
      child: Container(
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
              child: Icon(
                Icons.account_balance_wallet_rounded,
                size: 14,
                color: _brand,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              "₹${NumberFormat.decimalPattern().format(balance)}",
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFECECEC)),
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

  Widget _row(String label, Widget field) {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: Align(alignment: Alignment.centerRight, child: field),
        ),
      ],
    );
  }

  Widget _amountField() {
    return SizedBox(
      height: 40,
      width: 170,
      child: TextField(
        controller: _pointsController,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        cursorColor: _brand,
        decoration: _pillInputDecoration('Enter Amount'),
        onTap: _clearMessage,
        enabled: !_isSubmitting,
      ),
    );
  }

  Widget _jodiField() {
    return SizedBox(
      height: 40,
      width: 170,
      child: TextField(
        controller: _jodiDigitController,
        keyboardType: TextInputType.number,
        inputFormatters: [
          LengthLimitingTextInputFormatter(2),
          FilteringTextInputFormatter.digitsOnly,
        ],
        cursorColor: _brand,
        decoration: _pillInputDecoration('Bid Digits'),
        onTap: _clearMessage,
        onChanged: (v) {
          if (v.length == 2 && _pointsController.text.isNotEmpty) {
            _addBidAutomatically();
          }
        },
        enabled: !_isSubmitting,
      ),
    );
  }

  InputDecoration _pillInputDecoration(String hint) {
    return InputDecoration(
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
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide(color: _brand, width: 2),
      ),
    );
  }

  Widget _listHeaderRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Digit',
              style: GoogleFonts.poppins(
                color: _softGrey,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              'Points',
              style: GoogleFonts.poppins(
                color: _softGrey,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              'Game Type',
              style: GoogleFonts.poppins(
                color: _softGrey,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  Widget _bidRow(Map<String, String> bid, int index) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFECECEC)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              bid['digit'] ?? '',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              bid['points'] ?? '',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _brand.withOpacity(.08),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _brand.withOpacity(.25)),
                ),
                child: Text(
                  (bid['type'] ?? bid['gameType'] ?? '').toUpperCase(),
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: _brand,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .2,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: _isSubmitting ? null : () => _removeBid(index),
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
            splashRadius: 22,
            tooltip: 'Remove',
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
        border: Border.all(color: const Color(0xFFE8EAF0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            k,
            style: GoogleFonts.poppins(
              color: _softGrey,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            v,
            style: GoogleFonts.poppins(
              color: Colors.black87,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
