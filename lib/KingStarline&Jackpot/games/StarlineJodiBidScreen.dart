import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/KingStarline&Jackpot/StarlineBidService.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:intl/intl.dart';

import '../../Helper/UserController.dart';
import '../../components/AnimatedMessageBar.dart';
import '../../components/BidConfirmationDialog.dart';
import '../../components/BidFailureDialog.dart';
import '../../components/BidSuccessDialog.dart';

class StarlineJodiBidScreen extends StatefulWidget {
  final String title; // e.g. "Madhur Day"
  final String gameType; // e.g. "jodi"
  final int gameId; // TYPE id
  final String gameName; // e.g. "Jodi"

  const StarlineJodiBidScreen({
    Key? key,
    required this.title,
    required this.gameType,
    required this.gameId,
    required this.gameName,
  }) : super(key: key);

  @override
  State<StarlineJodiBidScreen> createState() => _StarlineJodiBidScreenState();
}

class _StarlineJodiBidScreenState extends State<StarlineJodiBidScreen> {
  final TextEditingController digitController = TextEditingController();
  final TextEditingController amountController = TextEditingController();

  final List<Map<String, String>> bids = [];
  late final GetStorage storage;
  late final StarlineBidService _bidService;

  late String accessToken;
  late String registerId;
  String walletBalance = '0';
  bool accountStatus = false;
  bool _isSubmitting = false;

  final String _deviceId =
      GetStorage().read('deviceId')?.toString() ?? 'flutter_device';
  final String _deviceName =
      GetStorage().read('deviceName')?.toString() ?? 'Flutter_App';

  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // 00..99 options for jodi
  final List<String> allJodiOptions = List.generate(
    100,
    (i) => i.toString().padLeft(2, '0'),
  );

  // Theme/colors to match screenshot
  static const Color bg = Color(0xfff2f2f2);
  static const Color card = Colors.white;
  static const Color border = Color(0xffe8e8e8);
  static const Color label = Color(0xff1c1c1c);
  static const Color hint = Color(0xff9aa0a6);
  static const Color primaryRed = Color(0xffe6463e);

  @override
  void initState() {
    super.initState();
    storage = GetStorage();
    _bidService = StarlineBidService(storage);
    walletBalance =
        (num.tryParse(userController.walletBalance.value)?.toInt() ?? 0)
            .toString();
    _loadInitialData();
    _setupStorageListeners();
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
  }

  void _setupStorageListeners() {
    storage.listenKey('walletBalance', (value) {
      if (!mounted) return;
      setState(() => walletBalance = value?.toString() ?? '0');
    });
  }

  // -------- market detect ----------
  Market _detectMarket() {
    final s = ('${widget.title} ${widget.gameName}').toLowerCase();
    return s.contains('jackpot') ? Market.jackpot : Market.starline;
  }

  // -------- messaging --------------
  void _showMessage(String msg, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _messageToShow = msg;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    setState(() => _messageToShow = null);
  }

  // -------- helpers ----------------
  int _getTotalPoints() {
    return bids.fold(
      0,
      (sum, b) => sum + (int.tryParse(b['amount'] ?? '0') ?? 0),
    );
  }

  Map<String, String> _buildBidMap() {
    final map = <String, String>{};
    for (final b in bids) {
      final d = b['digit'] ?? '';
      final a = b['amount'] ?? '0';
      if (d.isNotEmpty && int.tryParse(a) != null) map[d] = a;
    }
    return map;
  }

  // -------- add/remove -------------
  void _addBid() {
    _clearMessage();
    if (_isSubmitting) return;

    final jodi = digitController.text.trim();
    final amount = amountController.text.trim();

    if (jodi.length != 2 || int.tryParse(jodi) == null) {
      _showMessage('Please enter a valid 2-digit Jodi.', isError: true);
      return;
    }
    final amt = int.tryParse(amount);
    if (amt == null || amt < 10 || amt > 1000) {
      _showMessage('Amount must be between 10 and 1000.', isError: true);
      return;
    }
    if (bids.any((b) => b['digit'] == jodi)) {
      _showMessage('Jodi $jodi already exists.', isError: true);
      return;
    }

    setState(() {
      bids.add({'digit': jodi, 'amount': amount});
      digitController.clear();
      amountController.clear();
      _showMessage('Bid for Jodi $jodi added successfully!');
    });
  }

  void _removeBid(int idx) {
    if (_isSubmitting || idx < 0 || idx >= bids.length) return;
    setState(() {
      final removed = bids[idx]['digit'];
      bids.removeAt(idx);
      _showMessage('Bid for Jodi $removed removed.');
    });
  }

  // -------- confirm & submit -------
  void _showConfirmationDialog(int total) {
    _clearMessage();
    if (bids.isEmpty) {
      _showMessage('No bids added yet.', isError: true);
      return;
    }

    final currentBal = int.tryParse(walletBalance) ?? 0;
    if (total > currentBal) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final date = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    final rows = bids
        .map(
          (b) => {
            'digit': b['digit'] ?? '',
            'points': b['amount'] ?? '0',
            'type': 'Open',
            'pana': '',
            'jodi': b['digit'] ?? '',
          },
        )
        .toList();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: widget.gameName,
        gameDate: date,
        bids: rows,
        totalBids: rows.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: currentBal,
        walletBalanceAfterDeduction: (currentBal - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: _placeFinalBids,
      ),
    );
  }

  Future<bool> _placeFinalBids() async {
    if (!mounted) return false;
    setState(() => _isSubmitting = true);

    final total = _getTotalPoints();
    final bidMap = _buildBidMap();

    if (bidMap.isEmpty) {
      setState(() => _isSubmitting = false);
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            const BidFailureDialog(errorMessage: 'No valid bids to submit.'),
      );
      return false;
    }

    if (accessToken.isEmpty || registerId.isEmpty) {
      setState(() => _isSubmitting = false);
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
      final market = _detectMarket();

      final result = await _bidService.placeFinalBids(
        market: market,
        accessToken: accessToken,
        registerId: registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: accountStatus,
        bidAmounts: bidMap,
        gameType: widget.gameType,
        gameId: widget.gameId,
        totalBidAmount: total,
      );

      if (!mounted) return false;

      if (result['status'] == true) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const BidSuccessDialog(),
        );

        final dynamic serverBal =
            result['updatedWalletBalance'] ??
            result['data']?['updatedWalletBalance'] ??
            result['data']?['wallet_balance'];

        final int newBal =
            int.tryParse(serverBal?.toString() ?? '') ??
            ((int.tryParse(walletBalance) ?? 0) - total);

        setState(() {
          bids.clear();
          walletBalance = newBal.toString();
        });
        await _bidService.updateWalletBalance(newBal);
        userController.walletBalance.value = newBal.toString();

        _showMessage("Bid placed successfully!");
        setState(() => _isSubmitting = false);
        return true;
      } else {
        final err = (result['msg'] ?? 'Something went wrong').toString();
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => BidFailureDialog(errorMessage: err),
        );
        _showMessage(err, isError: true);
        setState(() => _isSubmitting = false);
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
      _showMessage('Unexpected error: $e', isError: true);
      setState(() => _isSubmitting = false);
      return false;
    }
  }

  @override
  void dispose() {
    digitController.dispose();
    amountController.dispose();
    super.dispose();
  }

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    final total = _getTotalPoints();

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _Header(
                  title:
                      "${widget.title.toUpperCase()}, ${widget.gameName.toUpperCase()}",
                  wallet: userController.walletBalance.value,
                  onBack: () => Navigator.pop(context),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      children: [
                        // Top form card
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _fieldLabel("Enter Points"),
                              _pillTextField(
                                controller: amountController,
                                hint: "Enter Amount",
                                keyboardType: TextInputType.number,
                                maxLen: 4,
                              ),
                              const SizedBox(height: 18),
                              _fieldLabel("Enter Jodi Digit"),
                              _digitAutocomplete(
                                controller: digitController,
                                hint: "Bid Digits",
                                options: allJodiOptions,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                "Tip: Type 2 digits to auto-add/update.",
                                style: TextStyle(fontSize: 12, color: hint),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton(
                                  onPressed: _isSubmitting ? null : _addBid,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isSubmitting
                                        ? Colors.grey
                                        : primaryRed,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(32),
                                    ),
                                    elevation: 0,
                                  ),
                                  child: const Text(
                                    "ADD BID",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Bids card
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Bids Added",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _tableHeader(),
                              const SizedBox(height: 6),
                              if (bids.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.only(top: 10, bottom: 6),
                                  child: Text(
                                    "No bids yet. Add some data!",
                                    style: TextStyle(color: hint, fontSize: 14),
                                  ),
                                )
                              else
                                ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: bids.length,
                                  separatorBuilder: (_, __) =>
                                      const Divider(height: 1),
                                  itemBuilder: (_, idx) =>
                                      _bidRow(bids[idx], idx),
                                ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 100),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // bottom sticky bar when bids exist
            if (bids.isNotEmpty)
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
                    color: card,
                    boxShadow: [
                      BoxShadow(color: Colors.black12, blurRadius: 8),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _miniStat(
                          title: "Total Bids",
                          value: bids.length.toString(),
                        ),
                      ),
                      Expanded(
                        child: _miniStat(
                          title: "Total Amount",
                          value: total.toString(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => _showConfirmationDialog(total),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryRed,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                            elevation: 0,
                          ),
                          child: const Text(
                            'SUBMIT BID',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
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
          ],
        ),
      ),
    );
  }

  // ---------- tiny widgets ----------

  Widget _bidRow(Map<String, String> bid, int index) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Text(bid['digit'] ?? '')),
          Expanded(child: Text(bid['amount'] ?? '')),
          Expanded(
            child: Text(
              widget.gameType.toUpperCase(),
              style: const TextStyle(color: Colors.green),
            ),
          ),
          IconButton(
            tooltip: "Remove",
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            onPressed: () => _removeBid(index),
          ),
        ],
      ),
    );
  }

  Widget _tableHeader() {
    const style = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: label,
    );
    return Row(
      children: const [
        Expanded(child: Text('Digit', style: style)),
        Expanded(child: Text('Points', style: style)),
        Expanded(child: Text('Game Type', style: style)),
        SizedBox(width: 40),
      ],
    );
  }

  static Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: label,
        ),
      ),
    );
  }

  static Widget _pillTextField({
    required TextEditingController controller,
    required String hint,
    required TextInputType keyboardType,
    required int maxLen,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLen,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
      ],
      decoration: InputDecoration(
        counterText: "",
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.grey),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: border, width: 1.6),
        ),
      ),
    );
  }

  static Widget _digitAutocomplete({
    required TextEditingController controller,
    required String hint,
    required List<String> options,
  }) {
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: FocusNode(),
      optionsBuilder: (textEditingValue) {
        if (textEditingValue.text.isEmpty)
          return const Iterable<String>.empty();
        return options.where((opt) => opt.startsWith(textEditingValue.text));
      },
      fieldViewBuilder: (context, c, focusNode, _) {
        return TextField(
          controller: c,
          focusNode: focusNode,
          keyboardType: TextInputType.number,
          maxLength: 2,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          decoration: InputDecoration(
            counterText: "",
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.grey),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: const BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: const BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: const BorderSide(color: border, width: 1.6),
            ),
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, opts) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, minWidth: 160),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: opts.length,
                itemBuilder: (_, i) {
                  final option = opts.elementAt(i);
                  return ListTile(
                    dense: true,
                    title: Text(option),
                    onTap: () => onSelected(option),
                  );
                },
              ),
            ),
          ),
        );
      },
      onSelected: (val) => controller.text = val,
    );
  }

  static Widget _miniStat({required String title, required String value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 12, color: hint, height: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

// ---------- header & card ----------

class _Header extends StatelessWidget {
  final String title;
  final String wallet;
  final VoidCallback onBack;

  const _Header({
    required this.title,
    required this.wallet,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _StarlineJodiBidScreenState.card,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          // circular red back button
          InkWell(
            onTap: onBack,
            borderRadius: BorderRadius.circular(28),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _StarlineJodiBidScreenState.primaryRed,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_outlined,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _StarlineJodiBidScreenState.bg,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined, size: 18),
                const SizedBox(width: 6),
                Text(
                  "₹ $wallet",
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: _StarlineJodiBidScreenState.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: child,
    );
  }
}
