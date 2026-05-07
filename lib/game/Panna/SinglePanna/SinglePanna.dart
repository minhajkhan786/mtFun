import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../BidService.dart';
import '../../../Helper/UserController.dart';
import '../../../components/AnimatedMessageBar.dart';
import '../../../components/BidConfirmationDialog.dart';
import '../../../components/BidFailureDialog.dart';
import '../../../components/BidSuccessDialog.dart';

const List<String> kSinglePana = [
  // ... (same list as your code)
  "120",
  "123",
  "124",
  "125",
  "126",
  "127",
  "128",
  "129",
  "130",
  "134",
  "135",
  "136",
  "137",
  "138",
  "139",
  "140",
  "145",
  "146",
  "147",
  "148",
  "149",
  "150",
  "156",
  "157",
  "158",
  "159",
  "160",
  "167",
  "168",
  "169",
  "170",
  "178",
  "179",
  "180",
  "189",
  "190",
  "230",
  "234",
  "235",
  "236",
  "237",
  "238",
  "239",
  "240",
  "245",
  "246",
  "247",
  "248",
  "249",
  "250",
  "256",
  "257",
  "258",
  "259",
  "260",
  "267",
  "268",
  "269",
  "270",
  "278",
  "279",
  "280",
  "289",
  "290",
  "340",
  "345",
  "346",
  "347",
  "348",
  "349",
  "350",
  "356",
  "357",
  "358",
  "359",
  "360",
  "367",
  "368",
  "369",
  "370",
  "378",
  "379",
  "380",
  "389",
  "390",
  "450",
  "456",
  "457",
  "458",
  "459",
  "460",
  "467",
  "468",
  "469",
  "470",
  "478",
  "479",
  "480",
  "489",
  "490",
  "560",
  "567",
  "568",
  "569",
  "570",
  "578",
  "579",
  "580",
  "589",
  "590",
  "670",
  "678",
  "679",
  "680",
  "689",
  "690",
  "780",
  "789",
  "790",
  "890",
];

class SinglePanaScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final String gameType; // "singlePana"
  final String gameName;
  final bool selectionStatus; // true => OPEN allowed

  const SinglePanaScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameType,
    this.gameName = "",
    required this.selectionStatus,
  }) : super(key: key);

  @override
  State<SinglePanaScreen> createState() => _SinglePanaScreenState();
}

class _SinglePanaScreenState extends State<SinglePanaScreen> {
  final TextEditingController _panaCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();

  // { digit: "120", amount: "10", type: "Open"/"Close" }
  final List<Map<String, String>> _bids = [];

  final GetStorage _storage = GetStorage();
  late final BidService _bidService;

  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;

  int _walletBalance = 0;
  bool _isApiCalling = false;

  String _selectedType = 'Open'; // UI selection

  // message bar
  String? _msg;
  bool _msgError = false;
  Key _msgKey = UniqueKey();
  Timer? _msgTimer;

  final userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // THEME
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _text = const Color(0xFF111827);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935); // red accents
  final double _radius = 22;

  @override
  void initState() {
    super.initState();
    _bidService = BidService(_storage);
    _loadInitial();
  }

  void _loadInitial() {
    _accessToken = _storage.read('accessToken') ?? '';
    _registerId = _storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;

    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;

    if (!widget.selectionStatus) _selectedType = 'Close';
  }

  @override
  void dispose() {
    _panaCtrl.dispose();
    _amountCtrl.dispose();
    _msgTimer?.cancel();
    super.dispose();
  }

  void _showMsg(String m, {bool err = false}) {
    _msgTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _msg = m;
      _msgError = err;
      _msgKey = UniqueKey();
    });
    _msgTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _msg = null);
    });
  }

  void _addBid() {
    if (_isApiCalling) return;
    final pana = _panaCtrl.text.trim();
    final amt = _amountCtrl.text.trim();

    if (!kSinglePana.contains(pana)) {
      _showMsg('Please enter a valid Single Pana.', err: true);
      return;
    }
    final int? parsed = int.tryParse(amt);
    if (parsed == null || parsed < 10 || parsed > 1000000) {
      _showMsg('Amount must be at least 10.', err: true);
      return;
    }

    setState(() {
      final idx = _bids.indexWhere(
        (b) => b['digit'] == pana && b['type'] == _selectedType,
      );
      if (idx != -1) {
        final current = int.tryParse(_bids[idx]['amount']!) ?? 0;
        _bids[idx]['amount'] = (current + parsed).toString();
      } else {
        _bids.add({'digit': pana, 'amount': amt, 'type': _selectedType});
      }
      _panaCtrl.clear();
      _amountCtrl.clear();
    });

    _showMsg('Added: $pana ($_selectedType) – ₹$amt');
  }

  void _removeBid(int i) {
    if (_isApiCalling) return;
    if (i < 0 || i >= _bids.length) return;
    setState(() => _bids.removeAt(i));
  }

  int _total() =>
      _bids.fold(0, (s, b) => s + (int.tryParse(b['amount'] ?? '0') ?? 0));

  void _confirm() {
    if (_bids.isEmpty) {
      _showMsg('Please add at least one bid.', err: true);
      return;
    }
    final total = _total();
    if (_walletBalance < total) {
      _showMsg('Insufficient wallet balance.', err: true);
      return;
    }

    final dialogRows = _bids
        .map(
          (b) => {
            'digit': b['digit']!,
            'pana': b['digit']!,
            'points': b['amount']!,
            'type': b['type']!,
          },
        )
        .toList();

    final dateText = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.title,
        gameDate: dateText,
        bids: dialogRows,
        totalBids: dialogRows.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          final ok = await _submitBySession();
          if (ok && mounted) setState(() => _bids.clear());
        },
      ),
    );
  }

  Future<bool> _submitBySession() async {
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

    Map<String, String> openMap = {};
    Map<String, String> closeMap = {};
    for (final b in _bids) {
      final d = b['digit']!;
      final a = b['amount']!;
      if (b['type'] == 'Open') {
        openMap[d] = a;
      } else {
        closeMap[d] = a;
      }
    }

    Future<bool> send(String session, Map<String, String> map) async {
      if (map.isEmpty) return true;
      final sum = map.values.fold<int>(0, (s, v) => s + (int.tryParse(v) ?? 0));

      final res = await _bidService.placeFinalBids(
        gameName: widget.title,
        accessToken: _accessToken,
        registerId: _registerId,
        deviceId: 'test_device_id_flutter',
        deviceName: 'test_device_name_flutter',
        accountStatus: _accountStatus,
        bidAmounts: map,
        selectedGameType: session, // "OPEN"/"CLOSE"
        gameId: widget.gameId,
        gameType: widget.gameType,
        totalBidAmount: sum,
      );

      log('SinglePana -> $session resp: $res');
      if (res['status'] == true) return true;

      final msg = res['msg'] ?? 'Place bid failed.';
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => BidFailureDialog(errorMessage: msg),
      );
      return false;
    }

    if (!mounted) return false;
    setState(() => _isApiCalling = true);

    final ok1 = await send('OPEN', openMap);
    final ok2 = await send('CLOSE', closeMap);

    if (!mounted) return false;
    setState(() => _isApiCalling = false);

    final ok = ok1 && ok2;
    if (ok) {
      final newBal = _walletBalance - _total();
      await _bidService.updateWalletBalance(newBal);
      if (mounted) {
        setState(() => _walletBalance = newBal);
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );
      }
    }
    return ok;
  }

  // -------------------- UI --------------------
  @override
  Widget build(BuildContext context) {
    final types = widget.selectionStatus
        ? const ['Open', 'Close']
        : const ['Close'];
    if (!types.contains(_selectedType)) _selectedType = types.first;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.4,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Colors.red,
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
          widget.title,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: Colors.black,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _WalletPill(
              amountRx: userController.walletBalance, // live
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
                // ---- Input Card
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Type selector (chips)
                        Text(
                          'Select Game Type',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          children: types.map((t) {
                            final bool enabled =
                                !(t == 'Open' && !widget.selectionStatus);
                            final bool selected = _selectedType == t;
                            return ChoiceChip(
                              label: Text(
                                t,
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              selected: selected,
                              onSelected: enabled
                                  ? (v) => setState(() => _selectedType = t)
                                  : null,
                              selectedColor: _primary.withOpacity(.12),
                              labelStyle: TextStyle(
                                color: enabled
                                    ? (selected ? _primary : _text)
                                    : Colors.grey,
                              ),
                              backgroundColor: Colors.white,
                              shape: StadiumBorder(
                                side: BorderSide(
                                  color: selected ? _primary : _border,
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 16),
                        Text(
                          'Enter Points',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: _amountCtrl,
                          hint: 'Enter Amount',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          borderColor: _border,
                        ),
                        const SizedBox(height: 14),

                        Text(
                          'Enter Single Pana',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _AutocompleteCapsule(
                          controller: _panaCtrl,
                          hint: 'Bid Pana',
                          radius: _radius,
                          options: kSinglePana,
                          borderColor: _border,
                        ),

                        const SizedBox(height: 8),
                        Text(
                          'Tip: Type 3 digits to auto-add/update.',
                          style: GoogleFonts.poppins(
                            color: _muted,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 12),

                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isApiCalling ? null : _addBid,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                            child: Text(
                              'ADD BID',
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

                // ---- Bids Added Card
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
                            _HeaderCell('Pana'),
                            _HeaderCell('Amount'),
                            _HeaderCell('Type'),
                            const SizedBox(width: 36),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_bids.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No Bids Added',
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
                                        b['digit']!,
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        b['amount']!,
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: _TypeChip(
                                          text: b['type']!,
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
                                          : () => _removeBid(i),
                                      tooltip: 'Remove',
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

            // ---- Bottom sticky summary
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: _bg,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                child: Row(
                  children: [
                    _StatChip(title: 'Bids', value: _bids.length.toString()),
                    const SizedBox(width: 10),
                    _StatChip(title: 'Points', value: _total().toString()),
                    const Spacer(),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _isApiCalling ? null : _confirm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(_radius),
                          ),
                        ),
                        child: Text(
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
              AnimatedMessageBar(
                key: _msgKey,
                message: _msg!,
                isError: _msgError,
                onDismissed: () => setState(() => _msg = null),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Reusable UI pieces (capsule theme) ----------------

class _WalletPill extends StatelessWidget {
  final RxString amountRx;
  final Color color;
  const _WalletPill({required this.amountRx, required this.color});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final amount = amountRx.value;
      return Container(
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
    });
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final double radius;
  const _Card({required this.child, required this.radius});

  @override
  Widget build(BuildContext context) {
    return Container(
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
  });

  @override
  Widget build(BuildContext context) {
    final base = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: borderColor ?? const Color(0xFFE5E7EB)),
    );
    final focused = base.copyWith(
      borderSide: BorderSide(
        color: borderColor ?? const Color(0xFF9CA3AF),
        width: 2,
      ),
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

class _AutocompleteCapsule extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final double radius;
  final List<String> options;
  final Color? borderColor;

  const _AutocompleteCapsule({
    required this.controller,
    required this.hint,
    required this.radius,
    required this.options,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Autocomplete<String>(
      optionsBuilder: (tv) {
        if (tv.text.isEmpty) return const Iterable<String>.empty();
        return options.where((p) => p.startsWith(tv.text));
      },
      onSelected: (s) => controller.text = s,
      fieldViewBuilder: (_, textCtrl, focusNode, __) {
        textCtrl.addListener(() => controller.text = textCtrl.text);
        final base = OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: borderColor ?? const Color(0xFFE5E7EB)),
        );
        final focused = base.copyWith(
          borderSide: BorderSide(
            color: borderColor ?? const Color(0xFF9CA3AF),
            width: 2,
          ),
        );
        return TextFormField(
          controller: textCtrl,
          focusNode: focusNode,
          cursorColor: const Color(0xFF9CA3AF),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(3),
          ],
          style: GoogleFonts.poppins(),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.poppins(color: const Color(0xFF9CA3AF)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            filled: true,
            fillColor: Colors.white,
            enabledBorder: base,
            focusedBorder: focused,
            border: base,
          ),
        );
      },
      optionsViewBuilder: (_, onSelected, opts) {
        final list = opts.toList();
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            child: SizedBox(
              width: 220,
              height: list.length > 6 ? 200 : list.length * 40,
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) => ListTile(
                  dense: true,
                  title: Text(list[i], style: GoogleFonts.poppins()),
                  onTap: () => onSelected(list[i]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HeaderCell extends StatelessWidget {
  final String text;
  const _HeaderCell(this.text);
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontWeight: FontWeight.w700,
          color: Color(0xFF6B7280),
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  final String text;
  final Color color;
  const _TypeChip({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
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
}

class _StatChip extends StatelessWidget {
  final String title;
  final String value;
  const _StatChip({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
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
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}
