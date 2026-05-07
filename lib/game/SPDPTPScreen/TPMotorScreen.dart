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

class TPMotorsBetScreen extends StatefulWidget {
  final String title;
  final String gameCategoryType; // e.g. "triplePanna"
  final int gameId;
  final String gameName;
  final bool selectionStatus; // true => Open + Close

  const TPMotorsBetScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
    required this.selectionStatus,
  });

  @override
  State<TPMotorsBetScreen> createState() => _TPMotorsBetScreenState();
}

class _TPMotorsBetScreenState extends State<TPMotorsBetScreen> {
  // ---------- Theme ----------
  final Color _bg = const Color(0xFFF6F7FB);
  final Color _muted = const Color(0xFF6B7280);
  final Color _border = const Color(0xFFE5E7EB);
  final Color _primary = const Color(0xFFE53935);
  final double _radius = 22;

  // -------- Session selection --------
  late String selectedGameBetType; // "Open" | "Close"

  // -------- Inputs --------
  final TextEditingController digitController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();

  // Valid Triple Panna list
  final List<String> triplePanaOptions = const [
    "000",
    "111",
    "222",
    "333",
    "444",
    "555",
    "666",
    "777",
    "888",
    "999",
  ];
  List<String> _suggestions = [];
  bool _showSuggestions = false;

  // -------- Entries by session --------
  final Map<String, List<Map<String, String>>> _entriesBySession = {
    'OPEN': <Map<String, String>>[],
    'CLOSE': <Map<String, String>>[],
  };

  // -------- Services / Auth / Wallet --------
  late GetStorage storage;
  late BidService _bidService;

  late String accessToken;
  late String registerId;
  bool accountStatus = false;
  late int walletBalance;

  final String _deviceId = 'test_device_id_flutter';
  final String _deviceName = 'test_device_name_flutter';

  // -------- Message bar --------
  String? _toast;
  bool _toastErr = false;
  Key _toastKey = UniqueKey();
  Timer? _toastTimer;
  bool _isApiCalling = false;

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  @override
  void initState() {
    super.initState();
    storage = GetStorage();
    _bidService = BidService(storage);
    _loadInitialData();

    final num? bal = num.tryParse(userController.walletBalance.value);
    walletBalance = bal?.toInt() ?? 0;

    digitController.addListener(_onDigitChanged);
    selectedGameBetType = widget.selectionStatus ? "Open" : "Close";
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus =
        userController.accountStatus.value ||
        (storage.read('accountStatus') ?? false);
  }

  @override
  void dispose() {
    digitController.removeListener(_onDigitChanged);
    digitController.dispose();
    pointsController.dispose();
    _toastTimer?.cancel();
    super.dispose();
  }

  // ---------- Helpers ----------
  void _showToast(String m, {bool err = false}) {
    _toastTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _toast = m;
      _toastErr = err;
      _toastKey = UniqueKey();
    });
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _clearToast() {
    if (!mounted) return;
    setState(() => _toast = null);
  }

  void _onDigitChanged() {
    final q = digitController.text.trim();
    if (q.isEmpty) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }
    setState(() {
      _suggestions = triplePanaOptions.where((d) => d.startsWith(q)).toList();
      _showSuggestions = _suggestions.isNotEmpty;
    });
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

  // ---------- Add / Remove ----------
  void _addEntry() {
    _clearToast();
    if (_isApiCalling) return;

    final digit = digitController.text.trim();
    final ptsStr = pointsController.text.trim();

    if (digit.length != 3 || int.tryParse(digit) == null) {
      _showToast('Enter a valid 3-digit number.', err: true);
      return;
    }
    if (!triplePanaOptions.contains(digit)) {
      _showToast('Invalid Triple Panna number.', err: true);
      return;
    }

    final pts = int.tryParse(ptsStr);
    if (pts == null || pts < 10 || pts > 1000) {
      _showToast('Points must be between 10 and 1000.', err: true);
      return;
    }

    final sessionUpper = selectedGameBetType.toUpperCase();
    final list = _entriesBySession[sessionUpper]!;
    final idx = list.indexWhere((e) => e['digit'] == digit);

    setState(() {
      if (idx != -1) {
        final curr = int.tryParse(list[idx]['amount'] ?? '0') ?? 0;
        list[idx]['amount'] = (curr + pts).toString();
        _showToast("Updated: $digit ($sessionUpper)");
      } else {
        list.add({
          "digit": digit,
          "amount": ptsStr,
          "type": sessionUpper,
          "gameType": widget.gameCategoryType,
        });
        _showToast("Added: $digit ($sessionUpper)");
      }
      digitController.clear();
      pointsController.clear();
      _showSuggestions = false;
    });
  }

  void _removeEntry(String sessionUpper, int index) {
    if (_isApiCalling) return;
    final removed = _entriesBySession[sessionUpper]![index]['digit'];
    setState(() => _entriesBySession[sessionUpper]!.removeAt(index));
    _showToast("Removed: $removed ($sessionUpper)");
  }

  // ---------- Submit (per session) ----------
  Future<bool> _placeBidsForSession(String sessionUpper) async {
    final list = _entriesBySession[sessionUpper]!;
    if (list.isEmpty) return true;

    final Map<String, String> payload = {};
    int sum = 0;
    for (final e in list) {
      final d = e['digit'] ?? '';
      final a = int.tryParse(e['amount'] ?? '0') ?? 0;
      if (d.isEmpty || a <= 0) continue;
      payload.update(
        d,
        (old) => (int.parse(old) + a).toString(),
        ifAbsent: () => a.toString(),
      );
      sum += a;
    }
    if (payload.isEmpty) return true;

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
      final result = await _bidService.placeFinalBids(
        gameName: widget.gameName,
        accessToken: accessToken,
        registerId: registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: accountStatus,
        bidAmounts: payload,
        selectedGameType: sessionUpper, // OPEN/CLOSE
        gameId: widget.gameId,
        gameType: widget.gameCategoryType,
        totalBidAmount: sum,
      );

      if (result['status'] == true) {
        final dynamic updatedRaw = result['updatedWalletBalance'];
        final int updatedBalance =
            int.tryParse(updatedRaw?.toString() ?? '') ?? (walletBalance - sum);
        setState(() {
          walletBalance = updatedBalance;
          _entriesBySession[sessionUpper]!.clear();
        });
        _bidService.updateWalletBalance(updatedBalance);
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

  // ---------- Unified confirmation ----------
  void _confirmAll() {
    _clearToast();
    if (_isApiCalling) return;

    final all = _allEntries();
    final totalAll = _totalPointsAll();

    if (all.isEmpty) {
      _showToast("No bids added.", err: true);
      return;
    }
    if (walletBalance < totalAll) {
      _showToast('Insufficient wallet balance.', err: true);
      return;
    }

    final whenStr = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final rows = all
        .map(
          (e) => {
            "digit": e['digit']!,
            "points": e['amount']!,
            "type": e['type']!,
            "pana": e['digit']!,
          },
        )
        .toList(growable: false);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: "${widget.gameName}, Triple Panna",
        gameDate: whenStr,
        bids: rows,
        totalBids: rows.length,
        totalBidsAmount: totalAll,
        walletBalanceBeforeDeduction: walletBalance,
        walletBalanceAfterDeduction: (walletBalance - totalAll).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameCategoryType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isApiCalling = true);

          bool ok = true;
          if (_hasEntries('OPEN')) ok = await _placeBidsForSession('OPEN');
          if (ok && _hasEntries('CLOSE'))
            ok = await _placeBidsForSession('CLOSE');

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

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    if (!widget.selectionStatus) selectedGameBetType = "Close";
    final all = _allEntries();
    final canSubmit = all.isNotEmpty && !_isApiCalling;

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
                          onChanged: (s) => setState(() {
                            selectedGameBetType = s;
                            _clearToast();
                          }),
                        ),
                        const SizedBox(height: 18),
                        _RowLabel('Enter 3-Digit Triple Panna'),
                        const SizedBox(height: 8),
                        _CapsuleField(
                          controller: digitController,
                          hint: '000 / 111 / 222 ...',
                          radius: _radius,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(3),
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          borderColor: _border,
                        ),
                        if (_showSuggestions && _suggestions.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _border),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(.05),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ListView.separated(
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              shrinkWrap: true,
                              itemBuilder: (_, i) {
                                final s = _suggestions[i];
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    s,
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onTap: () {
                                    setState(() {
                                      digitController.text = s;
                                      _showSuggestions = false;
                                      digitController.selection =
                                          TextSelection.fromPosition(
                                            TextPosition(offset: s.length),
                                          );
                                    });
                                  },
                                );
                              },
                              separatorBuilder: (_, __) =>
                                  Divider(height: 1, color: _border),
                              itemCount: _suggestions.length,
                            ),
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
                        if (all.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No bids added yet',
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

            // ---------- Sticky Footer ----------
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
                          onPressed: canSubmit ? _confirmAll : null,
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

            if (_toast != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedMessageBar(
                  key: _toastKey,
                  message: _toast!,
                  isError: _toastErr,
                  onDismissed: _clearToast,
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
      onTap: () {}, // keep focus smooth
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

/// Open/Close segmented pill control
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
    Widget seg(String label, bool enabled) {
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
        seg('Open', canOpen),
        const SizedBox(width: 10),
        seg('Close', true),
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
