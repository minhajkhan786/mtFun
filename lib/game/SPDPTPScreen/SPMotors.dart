import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class SPMotorsBetScreen extends StatefulWidget {
  final String title;
  final String gameCategoryType; // e.g. "spMotor"
  final int gameId;
  final String gameName;
  final bool selectionStatus; // if true => Open + Close; else only Close

  const SPMotorsBetScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
    required this.selectionStatus,
  });

  @override
  State<SPMotorsBetScreen> createState() => _SPMotorsBetScreenState();
}

class _SPMotorsBetScreenState extends State<SPMotorsBetScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // UI state
  late String selectedGameBetType; // "Open" | "Close"
  final TextEditingController bidController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();

  // Auth / env
  late GetStorage storage;
  late String accessToken;
  late String registerId;
  bool accountStatus = false;
  late int walletBalance;

  // Device
  final String _deviceId = 'qwert';
  final String _deviceName = 'sm2233';

  // Entries by session; each item: {pana, amount, type("OPEN"/"CLOSE")}
  final Map<String, List<Map<String, String>>> _entriesBySession = {
    'OPEN': <Map<String, String>>[],
    'CLOSE': <Map<String, String>>[],
  };

  // Toast bar
  String? _message;
  bool _isError = false;
  Key _messageKey = UniqueKey();
  Timer? _dismissTimer;

  bool _isApiCalling = false;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  @override
  void initState() {
    super.initState();
    storage = GetStorage();
    _loadInitialData();
    selectedGameBetType = widget.selectionStatus ? "Open" : "Close";
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    final num? bal = num.tryParse(userController.walletBalance.value);
    walletBalance = bal?.toInt() ?? 0;
  }

  @override
  void dispose() {
    bidController.dispose();
    pointsController.dispose();
    _dismissTimer?.cancel();
    super.dispose();
  }

  // -------------------- helpers --------------------
  void _showMessage(String msg, {bool isError = false}) {
    _dismissTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _message = msg;
      _isError = isError;
      _messageKey = UniqueKey();
    });
    _dismissTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _message = null);
    });
  }

  void _clearMessage() {
    if (mounted) setState(() => _message = null);
  }

  List<Map<String, String>> _allEntries() => [
    ..._entriesBySession['OPEN']!,
    ..._entriesBySession['CLOSE']!,
  ];

  int _totalPointsAll() => _allEntries().fold(
    0,
    (s, e) => s + (int.tryParse(e['amount'] ?? '0') ?? 0),
  );

  bool _hasEntries(String sessionUpper) =>
      _entriesBySession[sessionUpper]!.isNotEmpty;

  // -------------------- ADD (expand via API) --------------------
  Future<void> _addEntry() async {
    _clearMessage();
    if (_isApiCalling) return;

    final raw = bidController.text.trim();
    final amtStr = pointsController.text.trim();

    if (raw.isEmpty) {
      _showMessage('Please enter a number.', isError: true);
      return;
    }
    // SP Motor input: 3–7 digits allowed
    if (raw.length < 3 || raw.length > 7 || int.tryParse(raw) == null) {
      _showMessage('Please enter a valid number (3–7 digits).', isError: true);
      return;
    }

    final amt = int.tryParse(amtStr);
    if (amt == null || amt < 10 || amt > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }

    if (accessToken.isEmpty || registerId.isEmpty) {
      _showMessage('Authentication error. Please log in again.', isError: true);
      return;
    }

    setState(() => _isApiCalling = true);
    try {
      // IMPORTANT: send digit as STRING to keep leading zeros!
      final resp = await http
          .post(
            Uri.parse('${Constant.apiEndpoint}sp-motor-pana'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
              'deviceId': _deviceId,
              'deviceName': _deviceName,
              'accessStatus': accountStatus ? '1' : '0',
            },
            body: jsonEncode({
              "digit": raw, // string, NOT int
              "sessionType": selectedGameBetType.toLowerCase(),
              "amount": amt,
            }),
          )
          .timeout(const Duration(seconds: 30));

      final map = jsonDecode(resp.body);
      log('[sp-motor-pana] ${resp.statusCode} $map', name: 'SPMotor');

      if (resp.statusCode == 200 && map['status'] == true) {
        final info = (map['info'] ?? []) as List<dynamic>;
        if (info.isEmpty) {
          _showMessage('No valid bids found for this number.', isError: true);
        } else {
          final session = selectedGameBetType.toUpperCase();
          setState(() {
            for (final item in info) {
              final pana = item['pana']?.toString() ?? '';
              final itemAmt =
                  int.tryParse(item['amount']?.toString() ?? '') ?? amt;
              if (pana.isEmpty) continue;

              final list = _entriesBySession[session]!;
              final idx = list.indexWhere((e) => e['pana'] == pana);
              if (idx != -1) {
                final cur = int.tryParse(list[idx]['amount'] ?? '0') ?? 0;
                list[idx]['amount'] = (cur + itemAmt).toString();
              } else {
                list.add({
                  "pana": pana,
                  "amount": itemAmt.toString(),
                  "type": session, // OPEN/CLOSE
                });
              }
            }
          });
          _showMessage('Bids added from API.');
        }
        setState(() {
          bidController.clear();
          pointsController.clear();
        });
      } else {
        _showMessage(
          map['msg']?.toString() ?? 'Request failed.',
          isError: true,
        );
      }
    } catch (e) {
      log('sp-motor-pana error: $e', name: 'SPMotor');
      _showMessage('Network error. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isApiCalling = false);
    }
  }

  void _removeEntry(String sessionUpper, int index) {
    if (_isApiCalling) return;
    final list = _entriesBySession[sessionUpper]!;
    final removed = list[index]['pana'];
    setState(() => list.removeAt(index));
    _showMessage('Removed: $removed ($sessionUpper)');
  }

  // -------------------- CONFIRM & SUBMIT --------------------
  void _showConfirmationDialog() {
    _clearMessage();
    if (_isApiCalling) return;

    final all = _allEntries();
    if (all.isEmpty) {
      _showMessage('Please add at least one bid.', isError: true);
      return;
    }
    final total = _totalPointsAll();
    if (walletBalance < total) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final whenStr = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.gameName,
        gameDate: whenStr,
        bids: all
            .map(
              (e) => {
                "digit": e['pana']!, // show as Digit
                "points": e['amount']!,
                "type": e['type']!, // OPEN / CLOSE
                "pana": e['pana']!,
              },
            )
            .toList(growable: false),
        totalBids: all.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isApiCalling = true);

          bool ok = true;
          if (_hasEntries('OPEN')) ok = await _placeFinalForSession('OPEN');
          if (ok && _hasEntries('CLOSE'))
            ok = await _placeFinalForSession('CLOSE');

          if (mounted) setState(() => _isApiCalling = false);
          if (ok) {
            await showDialog(
              context: context,
              barrierDismissible: false,
              builder: (_) => const BidSuccessDialog(),
            );
          }
        },
      ),
    );
  }

  Future<bool> _placeFinalForSession(String sessionUpper) async {
    final list = _entriesBySession[sessionUpper]!;
    if (list.isEmpty) return true;

    final totalSession = list.fold<int>(
      0,
      (s, e) => s + (int.tryParse(e['amount'] ?? '0') ?? 0),
    );
    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    // CRITICAL: send PANA (not digit) for SP Motor
    final List<Map<String, dynamic>> bidRows = list.map((e) {
      final amt = int.tryParse(e['amount'] ?? '0') ?? 0;
      final pana = e['pana'] ?? '';
      return {
        "sessionType": sessionUpper, // "OPEN"/"CLOSE"
        "digit": "", // keep empty; API uses 'pana'
        "pana": pana,
        "bidAmount": amt,
      };
    }).toList();

    final body = jsonEncode({
      "registerId": registerId,
      "gameId": widget.gameId.toString(),
      "bidAmount": totalSession,
      "gameType": widget.gameCategoryType, // e.g. "spMotor"
      "bid": bidRows,
    });

    log('[BidAPI] Headers + Body → $headers | $body', name: 'BidAPI');

    try {
      final resp = await http.post(
        Uri.parse('${Constant.apiEndpoint}place-bid'),
        headers: headers,
        body: body,
      );
      log('[BidAPI] HTTP ${resp.statusCode}', name: 'BidAPI');

      final map = jsonDecode(resp.body);
      log('[BidAPI] Resp: $map', name: 'BidAPI');

      if (resp.statusCode == 200 &&
          (map['status'] == true || map['status'] == 'true')) {
        // update wallet locally
        final newBal = walletBalance - totalSession;
        await storage.write('walletBalance', newBal);
        setState(() {
          walletBalance = newBal;
          _entriesBySession[sessionUpper]!.clear();
        });
        return true;
      } else {
        final msg = map['msg']?.toString() ?? 'Place bid failed.';
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: msg),
        );
        return false;
      }
    } catch (e) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BidFailureDialog(
          errorMessage: 'Network error. Please check your internet connection.',
        ),
      );
      return false;
    }
  }

  // -------------------- UI --------------------
  @override
  Widget build(BuildContext context) {
    // keep selected valid if selectionStatus=false
    if (!widget.selectionStatus) selectedGameBetType = "Close";

    final all = _allEntries();
    final canSubmitAny = all.isNotEmpty && !_isApiCalling;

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
          style: GoogleFonts.poppins(
            color: Colors.black,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _WalletPill(
              amount: walletBalance.toString(),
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
                // ---------- Inputs Card ----------
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _RowLabel('Select Game Type'),
                        const SizedBox(height: 10),
                        _OpenClosePill(
                          selected: selectedGameBetType,
                          canOpen: widget.selectionStatus,
                          primary: _primary,
                          onChanged: (s) {
                            setState(() => selectedGameBetType = s);
                            _clearMessage();
                          },
                        ),
                        const SizedBox(height: 18),
                        _RowLabel('Enter Number (3–7 digits)'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: bidController,
                          hint: 'Enter Number',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(7),
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          borderColor: _border,
                        ),
                        const SizedBox(height: 14),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: pointsController,
                          hint: 'Enter Amount',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          borderColor: _border,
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
                                : Text(
                                    "ADD BID",
                                    style: GoogleFonts.poppins(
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

                // ---------- Bids Added ----------
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bids Added',
                          style: GoogleFonts.poppins(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Panna',
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Amount',
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Session',
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700,
                                  color: _muted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 36),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (all.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No data added yet',
                              style: GoogleFonts.poppins(color: _muted),
                            ),
                          )
                        else
                          ...all.asMap().entries.map((e) {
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
                                        b['pana'] ?? '',
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        b['amount'] ?? '',
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        b['type'] ?? '',
                                        style: GoogleFonts.poppins(),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        color: _primary,
                                      ),
                                      onPressed: _isApiCalling
                                          ? null
                                          : () {
                                              final sess = (b['type'] ?? '')
                                                  .toUpperCase();
                                              final idx =
                                                  _entriesBySession[sess]!
                                                      .indexWhere(
                                                        (m) => identical(m, b),
                                                      );
                                              if (idx != -1) {
                                                _removeEntry(sess, idx);
                                              }
                                            },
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

            // ---------- Sticky footer ----------
            if (all.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  color: _bg,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                  child: Row(
                    children: [
                      _StatChip(title: 'Bids', value: '${all.length}'),
                      const SizedBox(width: 10),
                      _StatChip(title: 'Points', value: '${_totalPointsAll()}'),
                      const Spacer(),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: canSubmitAny
                              ? _showConfirmationDialog
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: canSubmitAny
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
                              : Text(
                                  'SUBMIT',
                                  style: GoogleFonts.poppins(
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

            if (_message != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedMessageBar(
                  key: _messageKey,
                  message: _message!,
                  isError: _isError,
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
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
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
  final Color? borderColor;

  const _CapsuleField({
    required this.controller,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.inputFormatters,
    this.borderColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final base = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: borderColor ?? const Color(0xFFE5E7EB)),
    );
    final focused = base.copyWith(
      borderSide: const BorderSide(color: Color(0xFF9CA3AF), width: 2),
    );

    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      cursorColor: const Color(0xFF9CA3AF),
      style: GoogleFonts.poppins(),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.poppins(color: const Color(0xFF9CA3AF)),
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

/// Open/Close segmented big pill (uses "Open"/"Close")
class _OpenClosePill extends StatelessWidget {
  final String selected; // 'Open' | 'Close'
  final bool canOpen;
  final ValueChanged<String> onChanged;
  final Color primary;
  const _OpenClosePill({
    super.key,
    required this.selected,
    required this.canOpen,
    required this.onChanged,
    required this.primary,
  });

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, bool enabled) {
      final bool isSel = selected == label;
      return InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? () => onChanged(label) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: BoxDecoration(
            color: isSel ? primary : const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSel ? primary : const Color(0xFFE5E7EB),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSel)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.check, size: 16, color: Colors.white),
                ),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800,
                  color: isSel ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        pill('Open', canOpen),
        const SizedBox(width: 10),
        pill('Close', true),
      ],
    );
  }
}

class _RowLabel extends StatelessWidget {
  final String text;
  const _RowLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: GoogleFonts.poppins(fontWeight: FontWeight.w700));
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
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.poppins(
            color: Color(0xFF6B7280),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ],
    ),
  );
}
