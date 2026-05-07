// lib/screens/group_jodi_screen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';
import '../../ulits/Constents.dart';

class GroupJodiScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final String gameType; // e.g. "groupJodi"

  const GroupJodiScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameType,
  }) : super(key: key);

  @override
  State<GroupJodiScreen> createState() => _GroupJodiScreenState();
}

class _GroupJodiScreenState extends State<GroupJodiScreen> {
  // ---------- Theme ----------
  static const Color _bg = Color(0xFFF6F7FB);
  static const Color _muted = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE5E7EB);
  static const Color _primary = Color(0xFFE53935);
  final double _radius = 22;

  // Controllers
  final TextEditingController jodiController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();

  // Data
  final List<Map<String, String>> _bids = []; // {jodi, points}
  final List<String> allJodiOptions = List.generate(
    100,
    (i) => i.toString().padLeft(2, '0'),
  );

  // Auth / user
  final GetStorage _storage = GetStorage();
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  late String _accessToken;
  late String _registerId;
  late bool _accountActiveStatus;
  late int _walletBalance;

  late final String _deviceId;
  late final String _deviceName;

  // UI / state
  String? _msg;
  bool _msgIsError = false;
  Key _msgKey = UniqueKey();
  Timer? _msgTimer;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _accessToken = _storage.read('accessToken')?.toString() ?? '';
    _registerId = _storage.read('registerId')?.toString() ?? '';
    _accountActiveStatus = userController.accountStatus.value;
    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;

    _deviceId = _storage.read('deviceId')?.toString() ?? 'flutter_device';
    _deviceName = _storage.read('deviceName')?.toString() ?? 'Flutter_App';
  }

  @override
  void dispose() {
    jodiController.dispose();
    pointsController.dispose();
    _msgTimer?.cancel();
    super.dispose();
  }

  // ---------------- Message Bar ----------------
  void _showBar(String m, {bool error = false}) {
    _msgTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _msg = m;
      _msgIsError = error;
      _msgKey = UniqueKey();
    });
    _msgTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _msg = null);
    });
  }

  void _clearBar() {
    if (!mounted) return;
    setState(() => _msg = null);
  }

  // ---------------- Utils ----------------
  int _totalPoints() =>
      _bids.fold(0, (s, e) => s + (int.tryParse(e['points'] ?? '0') ?? 0));

  String _cutDigit(String d) {
    final v = int.parse(d);
    return ((v + 5) % 10).toString();
  }

  void _mergeOrAdd(String jodi, int pts) {
    final i = _bids.indexWhere((e) => e['jodi'] == jodi);
    if (i != -1) {
      final curr = int.tryParse(_bids[i]['points'] ?? '0') ?? 0;
      _bids[i]['points'] = (curr + pts).toString();
    } else {
      _bids.add({'jodi': jodi, 'points': pts.toString()});
    }
  }

  // ---------------- Add Bid (local generation) ----------------
  void _addBid() {
    _clearBar();
    if (_isSubmitting) return;

    final jodi = jodiController.text.trim();
    final pointsText = pointsController.text.trim();

    if (jodi.length != 2 || int.tryParse(jodi) == null) {
      _showBar('Please enter a valid 2-digit Jodi (00-99).', error: true);
      return;
    }
    final int? pts = int.tryParse(pointsText);
    if (pts == null || pts < 10 || pts > 1000) {
      _showBar('Points must be between 10 and 1000.', error: true);
      return;
    }

    // Generate 8 unique combos using cut-digit logic
    final d1 = jodi[0];
    final d2 = jodi[1];
    final c1 = _cutDigit(d1);
    final c2 = _cutDigit(d2);

    final Set<String> generated = {
      '$d1$d2',
      '$d1$c2',
      '$c1$d2',
      '$c1$c2',
      '$d2$d1',
      '$d2$c1',
      '$c2$d1',
      '$c2$c1',
    };

    // Wallet guard
    final addTotal = generated.length * pts;
    if (_totalPoints() + addTotal > _walletBalance) {
      _showBar('Insufficient wallet balance for these bids.', error: true);
      return;
    }

    setState(() {
      for (final g in generated) {
        _mergeOrAdd(g, pts);
      }
      jodiController.clear();
      pointsController.clear();
    });

    _showBar('Jodis added successfully!');
  }

  void _removeBid(int index) {
    if (_isSubmitting) return;
    final removed = _bids[index];
    setState(() {
      _bids.removeAt(index);
    });
    _showBar('Removed ${removed['jodi']}.');
  }

  // ---------------- Confirm & Submit ----------------
  void _confirm() {
    _clearBar();
    if (_bids.isEmpty) {
      _showBar('Please add bids before submitting.', error: true);
      return;
    }
    final total = _totalPoints();
    if (total > _walletBalance) {
      _showBar('Insufficient wallet balance.', error: true);
      return;
    }

    final when = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    final dialogBids = _bids
        .map(
          (e) => {
            'digit': e['jodi']!,
            'points': e['points']!,
            'type': 'Group Jodi',
            'pana': e['jodi']!,
          },
        )
        .toList();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.title,
        bids: dialogBids,
        totalBids: dialogBids.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameDate: when,
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isSubmitting = true);
          final ok = await _submitFinal();
          if (mounted) setState(() => _isSubmitting = false);
          if (ok && mounted) {
            setState(() => _bids.clear());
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

  Future<bool> _submitFinal() async {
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

    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': _accountActiveStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_accessToken',
    };

    final total = _totalPoints();

    final List<Map<String, dynamic>> bidList = _bids
        .map(
          (e) => {
            'sessionType': widget.gameType, // "groupJodi"
            'digit': e['jodi'],
            'pana': e['jodi'],
            'bidAmount': int.tryParse(e['points'] ?? '0') ?? 0,
          },
        )
        .toList();

    final body = jsonEncode({
      'registerId': _registerId,
      'gameId': widget.gameId,
      'bidAmount': total,
      'gameType': widget.gameType,
      'bid': bidList,
    });

    log('[place-bid] Headers: $headers', name: 'GroupJodiSubmit');
    log('[place-bid] Body   : $body', name: 'GroupJodiSubmit');

    try {
      final uri = Uri.parse('${Constant.apiEndpoint}place-bid');
      final res = await http.post(uri, headers: headers, body: body);
      final Map<String, dynamic> resp = json.decode(res.body);

      log('[place-bid] HTTP ${res.statusCode}', name: 'GroupJodiSubmit');
      log('[place-bid] Resp: $resp', name: 'GroupJodiSubmit');

      if (res.statusCode == 200 &&
          (resp['status'] == true || resp['status'] == 'true')) {
        final updatedRaw = resp['updatedWalletBalance'];
        final newBal =
            int.tryParse(updatedRaw?.toString() ?? '') ??
            (_walletBalance - total);

        await _storage.write('walletBalance', newBal);
        userController.walletBalance.value = newBal.toString();
        if (mounted) setState(() => _walletBalance = newBal);

        _clearBar();
        return true;
      } else {
        final msg =
            resp['msg']?.toString() ??
            'Place bid failed. Please try again later.';
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: msg),
        );
        return false;
      }
    } catch (e) {
      log('Error submit: $e', name: 'GroupJodiSubmit');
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

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    final totalPts = _totalPoints();
    final canSubmit = !_isSubmitting;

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
          widget.title.toUpperCase(),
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
                        _RowLabel('Enter Jodi'),
                        const SizedBox(height: 8),
                        _CapsuleAutocomplete(
                          controller: jodiController,
                          radius: _radius,
                          hint: 'Enter Jodi',
                          options: allJodiOptions,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(2),
                          ],
                          onTap: _clearBar,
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
                          onTap: _clearBar,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 46,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _addBid,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isSubmitting
                                  ? Colors.grey
                                  : _primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                            child: _isSubmitting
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
                                    "ADD BID",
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
                                'Game Type',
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
                              'No bids yet. Add some data!',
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
                                        b['jodi'] ?? '',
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
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _primary.withOpacity(.08),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: _primary.withOpacity(.25),
                                            ),
                                          ),
                                          child: const Text(
                                            'GROUP JODI',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: _primary,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: .2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: _primary,
                                      ),
                                      onPressed: _isSubmitting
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

            // -------- Sticky Bottom Bar --------
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: _bg,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                child: Row(
                  children: [
                    _StatChip(title: 'Bids', value: '${_bids.length}'),
                    const SizedBox(width: 10),
                    _StatChip(title: 'Points', value: '$totalPts'),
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
                        child: _isSubmitting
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

            // Toast/Message
            if (_msg != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedMessageBar(
                  key: _msgKey,
                  message: _msg!,
                  isError: _msgIsError,
                  onDismissed: _clearBar,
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
  final bool enabled;
  final VoidCallback? onTap;

  const _CapsuleField({
    required this.controller,
    required this.hint,
    required this.radius,
    this.keyboardType,
    this.inputFormatters,
    this.enabled = true,
    this.onTap,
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
      enabled: enabled,
      onTap: onTap,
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

class _CapsuleAutocomplete extends StatelessWidget {
  final TextEditingController controller;
  final double radius;
  final String hint;
  final List<String> options;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final VoidCallback? onTap;

  const _CapsuleAutocomplete({
    required this.controller,
    required this.radius,
    required this.hint,
    required this.options,
    this.keyboardType,
    this.inputFormatters,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final focusNode = FocusNode();
    final base = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
    );
    final focused = base.copyWith(
      borderSide: const BorderSide(color: Color(0xFF9CA3AF), width: 2),
    );

    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: focusNode,
      optionsBuilder: (text) {
        final t = text.text.trim();
        if (t.isEmpty) return const Iterable<String>.empty();
        return options.where((o) => o.startsWith(t));
      },
      onSelected: (val) => controller.text = val,
      fieldViewBuilder: (_, c, node, onFieldSubmitted) => TextField(
        controller: c,
        focusNode: node,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        cursorColor: const Color(0xFF9CA3AF),
        onTap: onTap,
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
      ),
      optionsViewBuilder: (context, onSelected, iterable) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220, minWidth: 140),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: iterable.length,
              itemBuilder: (_, i) {
                final opt = iterable.elementAt(i);
                return ListTile(
                  dense: true,
                  title: Text(opt),
                  onTap: () => onSelected(opt),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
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
