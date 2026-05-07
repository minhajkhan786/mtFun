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

import '../../../../components/AnimatedMessageBar.dart';
import '../../../../components/BidConfirmationDialog.dart';
import '../../../../components/BidFailureDialog.dart';
import '../../../../components/BidSuccessDialog.dart';
import '../../../ulits/Constents.dart';
import '../../Helper/UserController.dart';

class PanelGroupScreen extends StatefulWidget {
  final String title; // e.g., "RADHA NIGHT"
  final String gameCategoryType; // e.g., "panelgroup"
  final int gameId;
  final String gameName; // e.g., "PANEL GROUP"

  const PanelGroupScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
  });

  @override
  State<PanelGroupScreen> createState() => _PanelGroupScreenState();
}

class _PanelGroupScreenState extends State<PanelGroupScreen> {
  // -------- Theme --------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // UI controllers
  final TextEditingController panaInputController =
      TextEditingController(); // "e.g., 123, 445"
  final TextEditingController pointsController = TextEditingController();

  // Fixed session for Panel Group (no selector in UI)
  static const String _sessionUpper = 'OPEN';

  // Storage / auth / user
  final GetStorage _storage = GetStorage();
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  late String accessToken;
  late String registerId;
  late bool accountStatus;
  late int walletBalance;

  // Device (if not present, empty strings)
  late final String _deviceId = _storage.read('deviceId') ?? '';
  late final String _deviceName = _storage.read('deviceName') ?? '';

  // State
  bool _isApiCalling = false;
  String? _message;
  bool _isError = false;
  Key _msgKey = UniqueKey();

  // Entries: each {digit, amount, type("OPEN"), gameType("panelgroup")}
  final List<Map<String, String>> _entries = [];

  // Valid list (Panel Group allows standard 3-digit space)
  final Set<String> _validDigits = {
    "000",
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
    "120",
    "122",
    "123",
    "124",
    "125",
    "126",
    "127",
    "128",
    "129",
    "130",
    "133",
    "134",
    "135",
    "136",
    "137",
    "138",
    "139",
    "140",
    "144",
    "145",
    "146",
    "147",
    "148",
    "149",
    "150",
    "155",
    "156",
    "157",
    "158",
    "159",
    "160",
    "166",
    "167",
    "168",
    "169",
    "170",
    "177",
    "178",
    "179",
    "180",
    "188",
    "189",
    "190",
    "199",
    "200",
    "220",
    "222",
    "223",
    "224",
    "225",
    "226",
    "227",
    "228",
    "229",
    "230",
    "233",
    "234",
    "235",
    "236",
    "237",
    "238",
    "239",
    "240",
    "244",
    "245",
    "246",
    "247",
    "248",
    "249",
    "250",
    "255",
    "256",
    "257",
    "258",
    "259",
    "260",
    "266",
    "267",
    "268",
    "269",
    "270",
    "277",
    "278",
    "279",
    "280",
    "288",
    "289",
    "290",
    "299",
    "300",
    "330",
    "333",
    "334",
    "335",
    "336",
    "337",
    "338",
    "339",
    "340",
    "344",
    "345",
    "346",
    "347",
    "348",
    "349",
    "350",
    "355",
    "356",
    "357",
    "358",
    "359",
    "360",
    "366",
    "367",
    "368",
    "369",
    "370",
    "377",
    "378",
    "379",
    "380",
    "388",
    "389",
    "390",
    "399",
    "400",
    "440",
    "444",
    "445",
    "446",
    "447",
    "448",
    "449",
    "450",
    "455",
    "456",
    "457",
    "458",
    "459",
    "460",
    "466",
    "467",
    "468",
    "469",
    "470",
    "477",
    "478",
    "479",
    "480",
    "488",
    "489",
    "490",
    "499",
    "500",
    "550",
    "555",
    "556",
    "557",
    "558",
    "559",
    "560",
    "566",
    "567",
    "568",
    "569",
    "570",
    "577",
    "578",
    "579",
    "580",
    "588",
    "589",
    "590",
    "599",
    "600",
    "660",
    "666",
    "667",
    "668",
    "669",
    "670",
    "677",
    "678",
    "679",
    "680",
    "688",
    "689",
    "690",
    "699",
    "700",
    "770",
    "777",
    "778",
    "779",
    "780",
    "788",
    "789",
    "790",
    "799",
    "800",
    "880",
    "888",
    "889",
    "890",
    "899",
    "900",
    "990",
    "999",
  };

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    accessToken = _storage.read('accessToken') ?? '';
    registerId = _storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    final num? bal = num.tryParse(userController.walletBalance.value);
    walletBalance = bal?.toInt() ?? 0;
    setState(() {});
  }

  @override
  void dispose() {
    panaInputController.dispose();
    pointsController.dispose();
    super.dispose();
  }

  // -------- UI helpers --------
  void _showMsg(String m, {bool err = false}) {
    setState(() {
      _message = m;
      _isError = err;
      _msgKey = UniqueKey();
    });
  }

  void _clearMsg() {
    if (!mounted) return;
    setState(() => _message = null);
  }

  int _totalPoints() =>
      _entries.fold(0, (s, e) => s + (int.tryParse(e['amount'] ?? '0') ?? 0));

  // -------- Add flow: parse input -> expand via API -> merge --------
  Future<void> _onAddBid() async {
    _clearMsg();
    if (_isApiCalling) return;

    final raw = panaInputController.text.trim();
    final ptsStr = pointsController.text.trim();

    if (raw.isEmpty) {
      _showMsg('Please enter at least one 3-digit pana number.', err: true);
      return;
    }
    final pts = int.tryParse(ptsStr);
    if (pts == null || pts < 10 || pts > 1000) {
      _showMsg('Points must be between 10 and 1000.', err: true);
      return;
    }
    if (accessToken.isEmpty || registerId.isEmpty) {
      _showMsg('Authentication error. Please log in again.', err: true);
      return;
    }

    // Support multiple comma/space separated inputs: "123, 445 128"
    final seeds = raw
        .split(RegExp(r'[,\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    // Validate seeds
    for (final s in seeds) {
      if (s.length != 3 ||
          int.tryParse(s) == null ||
          !_validDigits.contains(s)) {
        _showMsg('Invalid pana: $s', err: true);
        return;
      }
    }

    setState(() => _isApiCalling = true);
    try {
      // Expand each seed via API (panel-group-pana)
      final List<String> allPanas = [];
      for (final seed in seeds) {
        final expanded = await _expandPanelGroup(seed);
        allPanas.addAll(expanded);
      }

      if (allPanas.isEmpty) {
        _showMsg('No valid panas returned from server.', err: true);
      } else {
        // Merge (dedupe by digit, accumulate points)
        setState(() {
          for (final d in allPanas) {
            final i = _entries.indexWhere((e) => e['digit'] == d);
            if (i != -1) {
              final curr = int.tryParse(_entries[i]['amount'] ?? '0') ?? 0;
              _entries[i]['amount'] = (curr + pts).toString();
            } else {
              _entries.add({
                'digit': d,
                'amount': pts.toString(),
                'type': _sessionUpper, // "OPEN"
                'gameType': widget.gameCategoryType, // "panelgroup"
              });
            }
          }
        });
        _showMsg('Added ${allPanas.length} bid(s).');
      }
    } catch (e) {
      _showMsg(e.toString(), err: true);
    } finally {
      if (!mounted) return;
      setState(() {
        _isApiCalling = false;
        pointsController.clear();
        panaInputController.clear();
      });
    }
  }

  Future<List<String>> _expandPanelGroup(String digit) async {
    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };
    final body = jsonEncode({
      'digit': digit,
      'sessionType': 'open',
      'amount': 0,
    });

    final resp = await http
        .post(
          Uri.parse('${Constant.apiEndpoint}panel-group-pana'),
          headers: headers,
          body: body,
        )
        .timeout(const Duration(seconds: 25));

    final map = jsonDecode(resp.body);
    log(
      'panel-group-pana [$digit] → ${resp.statusCode} | $map',
      name: 'PanelGroup',
    );

    if (resp.statusCode == 200 && map['status'] == true) {
      final List<dynamic> info = (map['info'] ?? []) as List<dynamic>;
      return info
          .map((e) => e['pana']?.toString())
          .whereType<String>()
          .where((s) => s.length == 3)
          .toList();
    } else {
      final msg = map['msg']?.toString() ?? 'Failed to expand pana';
      throw Exception(msg);
    }
  }

  void _removeAt(int index) {
    if (_isApiCalling) return;
    final removed = _entries[index]['digit'];
    setState(() => _entries.removeAt(index));
    _showMsg('Removed $removed');
  }

  // -------- Submit flow --------
  void _confirmSubmit() {
    _clearMsg();
    if (_isApiCalling) return;

    if (_entries.isEmpty) {
      _showMsg('Please add at least one bid.', err: true);
      return;
    }

    final total = _totalPoints();
    if (walletBalance < total) {
      _showMsg('Insufficient wallet balance.', err: true);
      return;
    }

    final when = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: "${widget.title}, PANEL GROUP",
        gameDate: when,
        bids: _entries
            .map(
              (e) => {
                "digit": e['digit']!,
                "points": e['amount']!,
                "type": e['type']!,
                "pana": e['digit']!,
              },
            )
            .toList(),
        totalBids: _entries.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          setState(() => _isApiCalling = true);
          final ok = await _placeFinalBids();
          if (!mounted) return;
          setState(() => _isApiCalling = false);
          if (ok) setState(() => _entries.clear());
        },
      ),
    );
  }

  Future<bool> _placeFinalBids() async {
    final cat = widget.gameCategoryType.toLowerCase();
    final String url = cat.contains('jackpot')
        ? '${Constant.apiEndpoint}place-jackpot-bid'
        : cat.contains('starline')
        ? '${Constant.apiEndpoint}place-starline-bid'
        : '${Constant.apiEndpoint}place-bid';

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

    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $accessToken',
    };

    final List<Map<String, dynamic>> bidRows = _entries.map((e) {
      final amt = int.tryParse(e['amount'] ?? '0') ?? 0;
      final digit = e['digit'] ?? '';
      return {
        "sessionType": _sessionUpper, // "OPEN"
        "digit": digit,
        "pana": digit,
        "bidAmount": amt,
      };
    }).toList();

    final body = jsonEncode({
      "registerId": registerId,
      "gameId": widget.gameId,
      "bidAmount": _totalPoints(),
      "gameType": cat,
      "bid": bidRows,
    });

    log('place-bid → $url');
    log('headers: $headers');
    log('body: $body');

    try {
      final resp = await http.post(
        Uri.parse(url),
        headers: headers,
        body: body,
      );
      final map = jsonDecode(resp.body);
      log('place-bid resp ${resp.statusCode} | $map');

      if (resp.statusCode == 200 &&
          (map['status'] == true || map['status'] == 'true')) {
        final newBal = walletBalance - _totalPoints();
        await _storage.write('walletBalance', newBal);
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
        final msg = map['msg']?.toString() ?? 'Unknown error.';
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: msg),
        );
        return false;
      }
    } catch (e) {
      log('place-bid error: $e');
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

  // -------- UI --------
  @override
  Widget build(BuildContext context) {
    final totalBids = _entries.length;
    final totalPoints = _totalPoints();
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
          "${widget.title}, PANEL GROUP",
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
                // ---------- Input Card ----------
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _RowLabel('Enter Panna numbers'),
                        const SizedBox(height: 8),
                        Text(
                          'You can add multiple pannas separated by comma or space (e.g., 123, 445 128).',
                          style: GoogleFonts.poppins(
                            color: _muted,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _CapsuleField(
                          controller: panaInputController,
                          hint: 'e.g., 123, 445, 128',
                          radius: _radius,
                          keyboardType: TextInputType.text,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9,\s]'),
                            ),
                            LengthLimitingTextInputFormatter(200),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _RowLabel('Enter Points'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: pointsController,
                          hint: 'Enter amount',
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
                            onPressed: _isApiCalling ? null : _onAddBid,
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
                        if (_entries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No bids added yet',
                              style: GoogleFonts.poppins(color: _muted),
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
                                          : () => _removeAt(i),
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

            // ---------- Sticky Footer ----------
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
                          onPressed: canSubmit ? _confirmSubmit : null,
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

            if (_message != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedMessageBar(
                  key: _msgKey,
                  message: _message!,
                  isError: _isError,
                  onDismissed: _clearMsg,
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
          style: GoogleFonts.poppins(
            color: const Color(0xFF6B7280),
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
