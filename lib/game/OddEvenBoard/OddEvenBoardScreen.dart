// lib/screens/odd_even_board_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';

import '../../BidService.dart';
import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';

enum GameType { odd, even }

enum LataDayType { open, close }

class OddEvenBoardScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final String gameType; // e.g. "oddEven"
  final String gameName;
  final bool
  selectionStatus; // true => OPEN + CLOSE visible, false => only CLOSE

  const OddEvenBoardScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameType,
    this.gameName = "",
    required this.selectionStatus,
  }) : super(key: key);

  @override
  State<OddEvenBoardScreen> createState() => _OddEvenBoardScreenState();
}

class _OddEvenBoardScreenState extends State<OddEvenBoardScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // Inputs
  GameType? _selectedGameType = GameType.odd;
  LataDayType? _selectedLataDayType;
  final TextEditingController _pointsController = TextEditingController();

  /// each entry: { digit, points, type: OPEN/CLOSE, group: ODD/EVEN }
  final List<Map<String, String>> _entries = [];

  // Auth / state
  final GetStorage storage = GetStorage();
  late String _accessToken;
  late String _registerId;
  late bool _accountStatus;
  late int _walletBalance;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // Services
  late final BidService _bidService;

  // Message bar
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _msgTimer;

  bool _isApiCalling = false;

  static const List<String> _oddDigits = ['1', '3', '5', '7', '9'];
  static const List<String> _evenDigits = ['0', '2', '4', '6', '8'];

  @override
  void initState() {
    super.initState();
    _bidService = BidService(storage);

    _accessToken = storage.read('accessToken') ?? '';
    _registerId = storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;

    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;

    _selectedLataDayType = widget.selectionStatus
        ? LataDayType.open
        : LataDayType.close;
  }

  @override
  void dispose() {
    _pointsController.dispose();
    _msgTimer?.cancel();
    super.dispose();
  }

  // -------- messages --------
  void _showMessage(String message, {bool isError = false}) {
    _msgTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = message;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _msgTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _messageToShow = null);
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    setState(() => _messageToShow = null);
  }

  // -------- helpers --------
  int _getTotalPoints() =>
      _entries.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));

  int _totalFor(String session) => _entries
      .where((e) => e['type'] == session)
      .fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));

  Map<String, String> _mapFor(String session) => {
    for (final e in _entries.where((e) => e['type'] == session))
      e['digit']!: e['points']!,
  };

  // -------- add / remove --------
  void _addEntry() {
    _clearMessage();
    if (_isApiCalling) return;

    final ptsTxt = _pointsController.text.trim();
    final pts = int.tryParse(ptsTxt);
    if (pts == null || pts < 10 || pts > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }
    if (_selectedGameType == null) {
      _showMessage('Please select Odd or Even.', isError: true);
      return;
    }

    final session = _selectedLataDayType == LataDayType.close
        ? 'CLOSE'
        : 'OPEN';
    final group = _selectedGameType == GameType.odd ? 'ODD' : 'EVEN';
    final digits = _selectedGameType == GameType.odd ? _oddDigits : _evenDigits;

    // wallet guard for this add (5 digits)
    final futureTotal = _getTotalPoints() + (pts * digits.length);
    if (futureTotal > _walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    setState(() {
      // merge by (digit + session)
      for (final d in digits) {
        final i = _entries.indexWhere(
          (e) => e['digit'] == d && e['type'] == session,
        );
        if (i != -1) {
          final curr = int.tryParse(_entries[i]['points'] ?? '0') ?? 0;
          _entries[i]['points'] = (curr + pts).toString();
        } else {
          _entries.add({
            'digit': d,
            'points': pts.toString(),
            'type': session,
            'group': group,
          });
        }
      }
      _pointsController.clear();
    });

    _showMessage('Added $group ($session): ${digits.join(", ")}');
  }

  void _deleteEntry(int index) {
    _clearMessage();
    setState(() {
      final removed = _entries.removeAt(index);
      _showMessage('Removed ${removed['digit']} (${removed['type']}).');
    });
  }

  // -------- confirm & submit (both sessions) --------
  void _showConfirmationDialog() {
    _clearMessage();
    if (_isApiCalling) return;

    if (_entries.isEmpty) {
      _showMessage('Please add at least one bid.', isError: true);
      return;
    }

    final totalAll = _getTotalPoints();
    if (_walletBalance < totalAll) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final bidsForDialog = _entries
        .map(
          (e) => {
            "digit": e['digit']!,
            "points": e['points']!,
            "type": e['type']!, // OPEN/CLOSE
            "pana": e['digit']!, // non-empty
          },
        )
        .toList();

    final whenStr = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.title,
        gameDate: whenStr,
        bids: bidsForDialog,
        totalBids: bidsForDialog.length,
        totalBidsAmount: totalAll,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - totalAll).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isApiCalling = true);
          final ok = await _submitBothSessions();
          if (mounted) setState(() => _isApiCalling = false);
          if (ok) setState(() => _entries.clear());
        },
      ),
    );
  }

  /// Submits OPEN and CLOSE in separate calls if present.
  Future<bool> _submitBothSessions() async {
    if (_accessToken.isEmpty || _registerId.isEmpty) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Authentication error. Please log in again.',
        ),
      );
      return false;
    }

    final hasOpen = _entries.any((e) => e['type'] == 'OPEN');
    final hasClose = _entries.any((e) => e['type'] == 'CLOSE');

    bool openOk = true;
    bool closeOk = true;
    int walletAfter = _walletBalance;

    Future<Map<String, dynamic>> _submitSession(
      String session,
      Map<String, String> bidMap,
      int sessionTotal,
    ) {
      return _bidService.placeFinalBids(
        gameName: widget.gameName,
        accessToken: _accessToken,
        registerId: _registerId,
        deviceId: storage.read('deviceId')?.toString() ?? 'odd_even_device',
        deviceName: storage.read('deviceName')?.toString() ?? 'OddEvenBoardApp',
        accountStatus: _accountStatus,
        bidAmounts: bidMap,
        selectedGameType: session, // "OPEN" or "CLOSE"
        gameId: widget.gameId,
        gameType: widget.gameType, // "oddEven"
        totalBidAmount: sessionTotal,
      );
    }

    if (hasOpen) {
      final openMap = _mapFor('OPEN');
      final openTotal = _totalFor('OPEN');
      final r = await _submitSession('OPEN', openMap, openTotal);
      if (r['status'] == true) {
        final dynamic updated = r['updatedWalletBalance'];
        walletAfter =
            int.tryParse(updated?.toString() ?? '') ??
            (walletAfter - openTotal);
        setState(() => _entries.removeWhere((e) => e['type'] == 'OPEN'));
      } else {
        openOk = false;
      }
    }

    if (hasClose) {
      final closeMap = _mapFor('CLOSE');
      final closeTotal = _totalFor('CLOSE');
      final r = await _submitSession('CLOSE', closeMap, closeTotal);
      if (r['status'] == true) {
        final dynamic updated = r['updatedWalletBalance'];
        walletAfter =
            int.tryParse(updated?.toString() ?? '') ??
            (walletAfter - closeTotal);
        setState(() => _entries.removeWhere((e) => e['type'] == 'CLOSE'));
      } else {
        closeOk = false;
      }
    }

    if (openOk || closeOk) {
      await _bidService.updateWalletBalance(walletAfter);
      userController.walletBalance.value = walletAfter.toString();
      setState(() => _walletBalance = walletAfter);
    }

    if (openOk && closeOk) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidSuccessDialog(),
      );
      _clearMessage();
      return true;
    }

    final msg = (!openOk && !closeOk)
        ? 'Place bid failed for all sessions. Please try again later.'
        : 'Some bids were placed, but others failed. Please review.';
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidFailureDialog(errorMessage: msg),
    );
    return false;
  }

  // -------- UI --------
  @override
  Widget build(BuildContext context) {
    final totalBids = _entries.length;
    final totalPoints = _getTotalPoints();
    final bool canSubmit = !_isApiCalling && _entries.isNotEmpty;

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
            padding: const EdgeInsets.only(right: 12),
            child: _WalletPill(
              amount: _walletBalance.toString(),
              color: _primary,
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
                        _RowLabel('Select Game Type'),
                        const SizedBox(height: 10),
                        _OpenClosePills(
                          showOpen: widget.selectionStatus,
                          value: _selectedLataDayType ?? LataDayType.close,
                          onChanged: (v) => setState(() {
                            _selectedLataDayType = v;
                            _clearMessage();
                          }),
                          radius: _radius,
                          selectedColor: _primary,
                          unselectedColor: const Color(0xFFF1F5F9),
                        ),
                        const SizedBox(height: 16),

                        _RowLabel('Choose Odd or Even'),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _ChipToggle(
                              label: 'Odd',
                              selected: _selectedGameType == GameType.odd,
                              onTap: () => setState(() {
                                _selectedGameType = GameType.odd;
                                _clearMessage();
                              }),
                              radius: _radius,
                            ),
                            const SizedBox(width: 10),
                            _ChipToggle(
                              label: 'Even',
                              selected: _selectedGameType == GameType.even,
                              onTap: () => setState(() {
                                _selectedGameType = GameType.even;
                                _clearMessage();
                              }),
                              radius: _radius,
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _pointsController,
                          hint: 'Enter points',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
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
                        if (_entries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No entries yet. Add some data!',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        else
                          ..._entries.asMap().entries.map((e) {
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
                                    Expanded(child: Text(b['type'] ?? '')),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        color: _primary,
                                      ),
                                      onPressed: _isApiCalling
                                          ? null
                                          : () => _deleteEntry(i),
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
            if (_entries.isNotEmpty)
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
  final String hint;
  final double radius;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  const _CapsuleField({
    required this.controller,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.inputFormatters,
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
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      cursorColor: const Color(0xFF9CA3AF),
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

class _ChipToggle extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double radius;
  const _ChipToggle({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(radius),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFFFE5E5) : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? const Color(0xFFE53935) : const Color(0xFFE5E7EB),
          width: 1.5,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: selected ? const Color(0xFFE53935) : Colors.black87,
        ),
      ),
    ),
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
      border: Border.all(color: const Color(0xFFE5E7EB)),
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

/// Screenshot-style Open/Close pill selector
class _OpenClosePills extends StatelessWidget {
  final bool showOpen; // selectionStatus
  final LataDayType value; // current value
  final ValueChanged<LataDayType> onChanged;
  final double radius;
  final Color selectedColor;
  final Color unselectedColor;

  const _OpenClosePills({
    super.key,
    required this.showOpen,
    required this.value,
    required this.onChanged,
    this.radius = 24,
    this.selectedColor = const Color(0xFFE53935),
    this.unselectedColor = const Color(0xFFF1F5F9),
  });

  @override
  Widget build(BuildContext context) {
    Widget pill({
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? selectedColor : unselectedColor,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 18, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        if (showOpen) ...[
          pill(
            label: 'Open',
            selected: value == LataDayType.open,
            onTap: () => onChanged(LataDayType.open),
          ),
          const SizedBox(width: 12),
        ],
        pill(
          label: 'Close',
          selected: value == LataDayType.close,
          onTap: () => onChanged(LataDayType.close),
        ),
      ],
    );
  }
}
