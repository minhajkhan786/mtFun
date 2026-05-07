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

class SpDpTpBoardScreen extends StatefulWidget {
  final String screenTitle; // e.g., "RADHA NIGHT, SP DP TP"
  final int gameId; // e.g., 26
  final String gameType; // e.g., "SPDPTP"
  final bool openSessionStatus; // if OPEN session available

  const SpDpTpBoardScreen({
    Key? key,
    required this.screenTitle,
    required this.gameId,
    required this.gameType,
    required this.openSessionStatus,
  }) : super(key: key);

  @override
  State<SpDpTpBoardScreen> createState() => _SpDpTpBoardScreenState();
}

class _SpDpTpBoardScreenState extends State<SpDpTpBoardScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // Inputs
  final TextEditingController _pointsController = TextEditingController();
  final TextEditingController _digitController =
      TextEditingController(); // single digit 0-9

  // Category (single-select)
  String _category = 'SP'; // SP | DP | TP

  // Session (OPEN/CLOSE)
  String _session = 'CLOSE';

  // Bids list: { digit(3), amount, gameType(SP/DP/TP), session(OPEN/CLOSE) }
  final List<Map<String, String>> _bids = [];

  // Services / State
  final storage = GetStorage();
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  late String accessToken;
  late String registerId;
  late bool accountStatus;
  late int walletBalance;

  late final String _deviceId =
      storage.read('deviceId') ?? 'test_device_id_flutter';
  late final String _deviceName =
      storage.read('deviceName') ?? 'test_device_name_flutter';

  bool _isApiCalling = false;

  // Message bar
  String? _msg;
  bool _msgErr = false;
  Key _msgKey = UniqueKey();
  Timer? _msgTimer;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    final num? bal = num.tryParse(userController.walletBalance.value);
    walletBalance = bal?.toInt() ?? 0;

    _session = widget.openSessionStatus ? 'OPEN' : 'CLOSE';
    setState(() {});
  }

  @override
  void dispose() {
    _pointsController.dispose();
    _digitController.dispose();
    _msgTimer?.cancel();
    super.dispose();
  }

  // --- helpers ---
  void _showMsg(String m, {bool err = false}) {
    _msgTimer?.cancel();
    setState(() {
      _msg = m;
      _msgErr = err;
      _msgKey = UniqueKey();
    });
    _msgTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _msg = null);
    });
  }

  void _clearMsg() {
    if (!mounted) return;
    setState(() => _msg = null);
  }

  int _totalPoints() =>
      _bids.fold(0, (s, e) => s + (int.tryParse(e['amount'] ?? '0') ?? 0));

  // --- API: bulk expand SP/DP/TP by a single digit into pannas ---
  Future<List<String>> _fetchBulk({
    required String category, // SP|DP|TP
    required int seed, // 0..9
    required int amount, // server may ignore
    required String session, // open|close
  }) async {
    final String endpoint = category == 'SP'
        ? 'single-pana-bulk'
        : category == 'DP'
        ? 'double-pana-bulk'
        : 'triple-pana-bulk';

    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    final body = jsonEncode({
      "game_id": widget.gameId.toString(),
      "register_id": registerId,
      "session_type": session, // "open"/"close"
      "digit": seed,
      "amount": amount,
    });

    final uri = Uri.parse('${Constant.apiEndpoint}$endpoint');
    final resp = await http
        .post(uri, headers: headers, body: body)
        .timeout(const Duration(seconds: 25));
    final map = jsonDecode(resp.body);

    log(
      '[BULK $category] $session seed=$seed → ${resp.statusCode} | $map',
      name: 'SPDPTP',
    );

    if (resp.statusCode == 200 && map['status'] == true) {
      final List<dynamic> info = (map['info'] ?? []) as List<dynamic>;
      return info
          .map((e) => e['pana']?.toString())
          .whereType<String>()
          .where((s) => s.length == 3)
          .toList();
    } else {
      final msg = map['msg']?.toString() ?? 'Failed to fetch bulk pannas';
      throw Exception(msg);
    }
  }

  // --- Add flow ---
  Future<void> _onAdd() async {
    _clearMsg();
    if (_isApiCalling) return;

    if (_session.isEmpty) {
      _showMsg('Select session OPEN/CLOSE.', err: true);
      return;
    }
    final dTxt = _digitController.text.trim();
    final pTxt = _pointsController.text.trim();

    if (dTxt.isEmpty || dTxt.length != 1 || int.tryParse(dTxt) == null) {
      _showMsg('Enter a single digit (0-9).', err: true);
      return;
    }
    final seed = int.parse(dTxt);
    if (seed < 0 || seed > 9) {
      _showMsg('Digit must be from 0 to 9.', err: true);
      return;
    }

    final pts = int.tryParse(pTxt);
    if (pts == null || pts < 10 || pts > 1000) {
      _showMsg('Points must be between 10 and 1000.', err: true);
      return;
    }

    if (accessToken.isEmpty || registerId.isEmpty) {
      _showMsg('Authentication error. Please log in again.', err: true);
      return;
    }

    setState(() => _isApiCalling = true);
    try {
      final pannas = await _fetchBulk(
        category: _category,
        seed: seed,
        amount: pts,
        session: _session.toLowerCase(),
      );

      if (pannas.isEmpty) {
        _showMsg('No panna found for the selection.', err: true);
      } else {
        setState(() {
          for (final p in pannas) {
            final idx = _bids.indexWhere(
              (e) =>
                  e['digit'] == p &&
                  e['gameType'] == _category &&
                  e['session'] == _session,
            );
            if (idx != -1) {
              final curr = int.tryParse(_bids[idx]['amount'] ?? '0') ?? 0;
              _bids[idx]['amount'] = (curr + pts).toString();
            } else {
              _bids.add({
                'digit': p,
                'amount': pts.toString(),
                'gameType': _category, // SP|DP|TP
                'session': _session, // OPEN|CLOSE
              });
            }
          }
        });
        _showMsg('Added ${pannas.length} bid(s).');
      }
    } catch (e) {
      _showMsg(e.toString(), err: true);
    } finally {
      if (!mounted) return;
      setState(() {
        _isApiCalling = false;
        _digitController.clear();
        _pointsController.clear();
      });
    }
  }

  void _remove(int index) {
    if (_isApiCalling) return;
    final removed = _bids[index];
    setState(() => _bids.removeAt(index));
    _showMsg('Removed ${removed['digit']} (${removed['gameType']})');
  }

  // --- Confirm & Submit ---
  void _confirm() {
    _clearMsg();
    if (_isApiCalling) return;

    if (_bids.isEmpty) {
      _showMsg('Please add at least one bid.', err: true);
      return;
    }

    final int total = _totalPoints();
    if (walletBalance < total) {
      _showMsg('Insufficient wallet balance.', err: true);
      return;
    }

    final rows = _bids
        .map(
          (b) => {
            "digit": b['digit']!,
            "points": b['amount']!,
            "type": "${b['gameType']} (${b['session']})",
            "pana": b['digit']!,
            "jodi": "",
          },
        )
        .toList();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.screenTitle,
        gameDate: DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now()),
        bids: rows,
        totalBids: rows.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          setState(() => _isApiCalling = true);
          final ok = await _submit();
          if (!mounted) return;
          setState(() => _isApiCalling = false);
          if (ok) setState(() => _bids.clear());
        },
      ),
    );
  }

  Future<bool> _submit() async {
    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    final bidRows = _bids
        .map(
          (b) => {
            "sessionType": b['session'], // OPEN/CLOSE
            "digit": b['digit'], // 3-digit panna
            "pana": b['digit'],
            "bidAmount": int.tryParse(b['amount'] ?? '0') ?? 0,
          },
        )
        .toList();

    final int total = _totalPoints();

    final body = jsonEncode({
      "registerId": registerId,
      "gameId": widget.gameId.toString(),
      "bidAmount": total,
      "gameType": widget.gameType, // "SPDPTP"
      "bid": bidRows,
    });

    final url = '${Constant.apiEndpoint}place-bid';
    log('[BidAPI] Headers: $headers');
    log('[BidAPI] Body   : $body');

    try {
      final resp = await http.post(
        Uri.parse(url),
        headers: headers,
        body: body,
      );
      log('[BidAPI] HTTP ${resp.statusCode}');
      final map = jsonDecode(resp.body);
      log('[BidAPI] Resp: $map');

      if (resp.statusCode == 200 &&
          (map['status'] == true || map['status'] == 'true')) {
        final newBal = walletBalance - total;
        await storage.write('walletBalance', newBal);
        if (!mounted) return true;
        setState(() => walletBalance = newBal);
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );
        _clearMsg();
        return true;
      } else {
        final msg =
            map['msg']?.toString() ??
            'Place bid failed. Please try again later.';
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

  // --- UI ---
  @override
  Widget build(BuildContext context) {
    final allEmpty = _bids.isEmpty;
    final totalBids = _bids.length;
    final totalPoints = _totalPoints();
    final canSubmit = !_isApiCalling && !allEmpty;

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
            child: _WalletPillStatic(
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
                // ---------- Inputs card ----------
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
                          selected: _session, // 'OPEN' | 'CLOSE'
                          canOpen: widget.openSessionStatus,
                          primary: _primary,
                          onChanged: (s) {
                            setState(() => _session = s);
                            _clearMsg();
                          },
                        ),
                        const SizedBox(height: 18),
                        _RowLabel('Select Category'),
                        const SizedBox(height: 10),
                        _CategoryPill(
                          selected: _category,
                          primary: _primary,
                          onChanged: (c) => setState(() => _category = c),
                        ),
                        const SizedBox(height: 18),
                        _RowLabel('Enter Single Digit'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _digitController,
                          hint: '0-9',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(1),
                          ],
                          borderColor: _border,
                        ),
                        const SizedBox(height: 14),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _pointsController,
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
                            onPressed: _isApiCalling ? null : _onAdd,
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
                                    "ADD",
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
                                'Digit',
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
                                'Game Type',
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
                        if (_bids.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No Bids Placed',
                              style: GoogleFonts.poppins(color: _muted),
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
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: _TypeChip(
                                          text:
                                              "${b['gameType']} (${b['session']})",
                                          color: _primary,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline,
                                        color: _primary,
                                      ),
                                      onPressed: _isApiCalling
                                          ? null
                                          : () => _remove(i),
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
            if (!allEmpty)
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
                          onPressed: canSubmit ? _confirm : null,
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

            if (_msg != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedMessageBar(
                  key: _msgKey,
                  message: _msg!,
                  isError: _msgErr,
                  onDismissed: _clearMsg,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ================= Reusable UI widgets (same theme) ================= */

class _RowLabel extends StatelessWidget {
  final String text;
  const _RowLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: GoogleFonts.poppins(fontWeight: FontWeight.w700));
}

class _WalletPillStatic extends StatelessWidget {
  final String amount;
  final Color color;
  const _WalletPillStatic({
    required this.amount,
    required this.color,
    super.key,
  });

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

class _TypeChip extends StatelessWidget {
  final String text;
  final Color color;
  const _TypeChip({required this.text, required this.color, super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xFFF9FAFB),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Color(0xFFE5E7EB)),
    ),
    child: Text(
      text,
      style: GoogleFonts.poppins(
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
        color: color,
      ),
    ),
  );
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

/// Open/Close segmented big pill
class _OpenClosePill extends StatelessWidget {
  final String selected; // 'OPEN' | 'CLOSE'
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
                label[0] + label.substring(1).toLowerCase(),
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
        pill('OPEN', canOpen),
        const SizedBox(width: 10),
        pill('CLOSE', true),
      ],
    );
  }
}

/// SP / DP / TP segmented pills
class _CategoryPill extends StatelessWidget {
  final String selected; // SP|DP|TP
  final ValueChanged<String> onChanged;
  final Color primary;
  const _CategoryPill({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.primary,
  });

  @override
  Widget build(BuildContext context) {
    Widget pill(String label) {
      final isSel = selected == label;
      return InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onChanged(label),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: isSel ? primary : const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSel ? primary : const Color(0xFFE5E7EB),
            ),
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w800,
              color: isSel ? Colors.white : Colors.black87,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        pill('SP'),
        const SizedBox(width: 8),
        pill('DP'),
        const SizedBox(width: 8),
        pill('TP'),
      ],
    );
  }
}
