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

class BidEntry {
  final String digit;
  final String points;
  final String type; // "OPEN" / "CLOSE"
  BidEntry({required this.digit, required this.points, required this.type});
}

class SingleDigitsBulkScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final String gameName;
  final String gameType; // e.g. "singleDigits"
  final bool selectionStatus; // true -> OPEN allowed, false -> only CLOSE

  const SingleDigitsBulkScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameType,
    required this.selectionStatus,
  }) : super(key: key);

  @override
  State<SingleDigitsBulkScreen> createState() => _SingleDigitsBulkScreenState();
}

class _SingleDigitsBulkScreenState extends State<SingleDigitsBulkScreen> {
  // Theme tokens
  static const Color _surface = Color(0xFFF7F8FA);
  static const Color _softGrey = Color(0xFF8B8F97);
  final Color _brand = ColorsR.appColorRed;

  // State
  String selectedGameType = 'OPEN';
  final TextEditingController pointsController = TextEditingController();
  final List<BidEntry> bidEntries = [];

  late final GetStorage storage;
  late final BidService _bidService;

  late String _accessToken;
  late String _registerId;
  late bool _accountStatus;
  int _walletBalance = 0;

  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  bool _isApiCalling = false;

  // device (mock)
  final String _deviceId = 'test_device_id_flutter';
  final String _deviceName = 'test_device_name_flutter';

  final UserController userController = Get.put(UserController());

  @override
  void initState() {
    super.initState();
    storage = GetStorage();
    _bidService = BidService(storage);
    _loadInitialData();

    final double asDouble =
        double.tryParse(userController.walletBalance.value) ?? 0;
    _walletBalance = asDouble.toInt();
  }

  Future<void> _loadInitialData() async {
    _accessToken = storage.read('accessToken') ?? '';
    _registerId = storage.read('registerId') ?? '';
    _accountStatus = storage.read('accountStatus') ?? false;

    // if OPEN session not allowed, force CLOSE
    if (!widget.selectionStatus) selectedGameType = 'CLOSE';
  }

  @override
  void dispose() {
    pointsController.dispose();
    _messageDismissTimer?.cancel();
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

  int _getTotalPoints() =>
      bidEntries.fold(0, (s, e) => s + (int.tryParse(e.points) ?? 0));

  // ===== Actions =====

  void onNumberPressed(String number) {
    _clearMessage();
    if (_isApiCalling) return;

    final amount = pointsController.text.trim();
    if (amount.isEmpty) {
      _showMessage('Please enter an amount first.', isError: true);
      return;
    }
    final parsed = int.tryParse(amount);
    if (parsed == null || parsed < 10 || parsed > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }

    int currentTotal = _getTotalPoints();
    final existingIndex = bidEntries.indexWhere(
      (e) => e.digit == number && e.type == selectedGameType,
    );
    if (existingIndex != -1) {
      currentTotal -= (int.tryParse(bidEntries[existingIndex].points) ?? 0);
    }
    final newTotal = currentTotal + parsed;
    if (newTotal > _walletBalance) {
      _showMessage(
        'Insufficient wallet balance to place these bids.',
        isError: true,
      );
      return;
    }

    final newEntry = BidEntry(
      digit: number,
      points: amount,
      type: selectedGameType,
    );

    setState(() {
      if (existingIndex != -1) {
        bidEntries[existingIndex] = newEntry;
        _showMessage('Updated: $number ($selectedGameType) → $amount');
      } else {
        bidEntries.add(newEntry);
        _showMessage('Added: $number → $amount');
      }
    });
  }

  void _removeEntry(BidEntry e) {
    if (_isApiCalling) return;
    setState(() {
      bidEntries.removeWhere((x) => x.digit == e.digit && x.type == e.type);
    });
    _showMessage('Removed: ${e.digit} (${e.type})');
  }

  void _showConfirmationDialog() {
    _clearMessage();
    if (bidEntries.isEmpty) {
      _showMessage('Please add at least one bid.', isError: true);
      return;
    }
    final total = _getTotalPoints();
    if (_walletBalance < total) {
      _showMessage(
        'Insufficient wallet balance to place these bids.',
        isError: true,
      );
      return;
    }

    final String dateStr = DateFormat(
      'dd MMM yyyy, hh:mm a',
    ).format(DateTime.now());

    final bidsForDialog = bidEntries
        .map(
          (b) => {
            "digit": b.digit,
            "points": b.points,
            "type": b.type,
            "pana": "",
          },
        )
        .toList();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: "${widget.gameName} - ${widget.gameType}",
        gameDate: dateStr,
        bids: bidsForDialog,
        totalBids: bidEntries.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: _placeFinalBids,
      ),
    );
  }

  Future<void> _placeFinalBids() async {
    setState(() => _isApiCalling = true);

    final Map<String, String> bidsForService = {
      for (final b in bidEntries) b.digit: b.points,
    };

    final result = await _bidService.placeFinalBids(
      gameName: widget.gameName,
      accessToken: _accessToken,
      registerId: _registerId,
      deviceId: _deviceId,
      deviceName: _deviceName,
      accountStatus: _accountStatus,
      bidAmounts: bidsForService,
      gameId: widget.gameId,
      gameType: widget.gameType,
      totalBidAmount: _getTotalPoints(),
      selectedGameType: _titleCase(selectedGameType), // Open/Close
    );

    if (!mounted) {
      setState(() => _isApiCalling = false);
      return;
    }

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => result['status'] == true
          ? const BidSuccessDialog()
          : BidFailureDialog(errorMessage: result['msg']),
    );

    if (!mounted) return;

    if (result['status'] == true) {
      final int newBalance = _walletBalance - _getTotalPoints();
      setState(() {
        _walletBalance = newBalance;
        bidEntries.clear();
        pointsController.clear();
      });
      await _bidService.updateWalletBalance(newBalance);
      _showMessage('Bids submitted successfully!');
    }

    setState(() => _isApiCalling = false);
  }

  String _titleCase(String v) =>
      v.isEmpty ? v : "${v[0]}${v.substring(1).toLowerCase()}";

  // ===== UI =====

  @override
  Widget build(BuildContext context) {
    final totalAmount = _getTotalPoints();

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
          widget.title,
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 17,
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    _sectionCard(
                      child: Column(
                        children: [
                          _row(
                            "Select Game Type",
                            _gameTypeSegment(), // ← NEW segmented selector
                          ),
                          const SizedBox(height: 12),
                          _row("Enter Points", _buildPointsField()),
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
                            'Select Digits',
                            style: GoogleFonts.poppins(
                              color: _softGrey,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _numberPad(),
                          if (bidEntries.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Divider(color: Colors.grey.shade200, height: 1),
                            const SizedBox(height: 10),
                            _listHeaderRow(),
                            const SizedBox(height: 6),
                            ...bidEntries.map(_bidRow).toList(),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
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

            // Bottom sticky bar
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
                    _miniStat('Bids', '${bidEntries.length}'),
                    const SizedBox(width: 14),
                    _miniStat('Points', '$totalAmount'),
                    const Spacer(),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: (_isApiCalling || bidEntries.isEmpty)
                            ? null
                            : _showConfirmationDialog,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: (_isApiCalling || bidEntries.isEmpty)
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

  // ===== Sub-widgets =====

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

  // ---------- NEW: Segmented Open/Close pills ----------
  Widget _gameTypeSegment() {
    final bool openEnabled = widget.selectionStatus; // market open?
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _choicePill(
          label: 'Open',
          value: 'OPEN',
          selected: selectedGameType == 'OPEN',
          enabled: openEnabled && !_isApiCalling,
          onTap: () {
            if (!openEnabled || _isApiCalling) return;
            setState(() {
              selectedGameType = 'OPEN';
              _clearMessage();
            });
          },
        ),
        const SizedBox(width: 10),
        _choicePill(
          label: 'Close',
          value: 'CLOSE',
          selected: selectedGameType == 'CLOSE',
          enabled: !_isApiCalling, // close is always enabled
          onTap: () {
            if (_isApiCalling) return;
            setState(() {
              selectedGameType = 'CLOSE';
              _clearMessage();
            });
          },
        ),
      ],
    );
  }

  Widget _choicePill({
    required String label,
    required String value,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final bg = selected ? _brand : const Color(0xFFF1F2F6);
    final fg = selected ? Colors.white : Colors.black87;
    final borderColor = selected ? _brand : const Color(0xFFE6E8EF);

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? onTap : null,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.check, size: 16, color: Colors.white),
                ),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  // -----------------------------------------------------

  Widget _buildPointsField() {
    return SizedBox(
      height: 38,
      width: 170,
      child: TextFormField(
        controller: pointsController,
        cursorColor: _brand,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        style: GoogleFonts.poppins(fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Enter Amount',
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 0,
          ),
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
        ),
        onTap: _clearMessage,
        enabled: !_isApiCalling,
      ),
    );
  }

  Widget _numberPad() {
    const numbers = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: numbers.map((n) {
        final existing = bidEntries.firstWhereOrNull(
          (e) => e.digit == n && e.type == selectedGameType,
        );
        return GestureDetector(
          onTap: _isApiCalling ? null : () => onNumberPressed(n),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: _isApiCalling ? Colors.grey : _brand,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _isApiCalling
                      ? []
                      : const [
                          BoxShadow(
                            color: Color(0x22000000),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                ),
                child: Center(
                  child: Text(
                    n,
                    style: GoogleFonts.poppins(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (existing != null)
                Positioned(
                  right: -4,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _brand.withOpacity(.35)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x22000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      existing.points,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _brand,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _listHeaderRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              'Digit',
              style: GoogleFonts.poppins(
                color: _softGrey,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Points',
              style: GoogleFonts.poppins(
                color: _softGrey,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Type',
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

  Widget _bidRow(BidEntry e) {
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
            flex: 2,
            child: Text(
              e.digit,
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              e.points,
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            flex: 2,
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
                  e.type,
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
            onPressed: _isApiCalling ? null : () => _removeEntry(e),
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

// helper
extension IterableExtension<E> on Iterable<E> {
  E? firstWhereOrNull(bool Function(E element) test) {
    for (final e in this) {
      if (test(e)) return e;
    }
    return null;
  }
}
