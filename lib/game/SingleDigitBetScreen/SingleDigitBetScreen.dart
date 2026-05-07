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

class SingleDigitBetScreen extends StatefulWidget {
  final String title;
  final String gameCategoryType;
  final int gameId;
  final String gameName;
  final bool selectionStatus;

  const SingleDigitBetScreen({
    super.key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameCategoryType,
    required this.selectionStatus,
  });

  @override
  State<SingleDigitBetScreen> createState() => _SingleDigitBetScreenState();
}

class _SingleDigitBetScreenState extends State<SingleDigitBetScreen> {
  // THEME
  static const Color _surface = Color(0xFFF7F8FA);
  static const Color _brand = Color(0xFFE74C3C);
  static const Color _softGrey = Color(0xFF8B8F97);
  static const Color _border = Color(0xFFECECEC);

  final List<String> gameTypesOptions = ["Open", "Close"];
  late String selectedGameBetType;

  final TextEditingController digitController = TextEditingController();
  final TextEditingController pointsController = TextEditingController();

  final List<String> digitOptions = [
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
  ];
  List<String> filteredDigitOptions = [];
  bool _isDigitSuggestionsVisible = false;

  List<Map<String, String>> addedEntries = [];
  late GetStorage storage = GetStorage();
  late BidService _bidService;
  late String accessToken;
  late String registerId;
  late String preferredLanguage;
  bool accountStatus = false;
  late int walletBalance;
  bool _isApiCalling = false;

  final UserController userController = Get.put(UserController());

  final String _deviceId = 'test_device_id_flutter';
  final String _deviceName = 'test_device_name_flutter';

  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _messageDismissTimer;

  @override
  void initState() {
    super.initState();
    _bidService = BidService(storage);
    _loadInitialData();

    double _walletBalance = double.parse(userController.walletBalance.value);
    walletBalance = _walletBalance.toInt();

    digitController.addListener(_onDigitChanged);
  }

  void _onDigitChanged() {
    final text = digitController.text;
    if (text.isEmpty) {
      setState(() {
        filteredDigitOptions = [];
        _isDigitSuggestionsVisible = false;
      });
      return;
    }
    setState(() {
      filteredDigitOptions = digitOptions
          .where((option) => option.startsWith(text))
          .toList();
      _isDigitSuggestionsVisible = filteredDigitOptions.isNotEmpty;
    });
  }

  Future<void> _loadInitialData() async {
    accessToken = storage.read('accessToken') ?? '';
    registerId = storage.read('registerId') ?? '';
    accountStatus = userController.accountStatus.value;
    preferredLanguage = storage.read('selectedLanguage') ?? 'en';

    selectedGameBetType = widget.selectionStatus
        ? gameTypesOptions[0]
        : gameTypesOptions[1];
  }

  @override
  void dispose() {
    digitController.removeListener(_onDigitChanged);
    digitController.dispose();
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
    if (mounted) {
      setState(() {
        _messageToShow = null;
      });
    }
    _messageDismissTimer?.cancel();
  }

  void _addEntry() {
    _clearMessage();
    if (_isApiCalling) return;

    final digit = digitController.text.trim();
    final points = pointsController.text.trim();

    if (digit.isEmpty) {
      _showMessage('Please enter a digit.', isError: true);
      return;
    }
    if (digit.length != 1 || !digitOptions.contains(digit)) {
      _showMessage('Please enter a valid single digit (0-9).', isError: true);
      return;
    }
    if (points.isEmpty) {
      _showMessage('Please enter an Amount.', isError: true);
      return;
    }

    int? parsedPoints = int.tryParse(points);
    if (parsedPoints == null || parsedPoints < 10 || parsedPoints > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }

    int currentTotalPoints = _getTotalPoints();
    int pointsForThisBid = parsedPoints;

    final existingEntryIndex = addedEntries.indexWhere(
      (entry) =>
          entry['digit'] == digit && entry['type'] == selectedGameBetType,
    );

    if (existingEntryIndex != -1) {
      currentTotalPoints -=
          (int.tryParse(addedEntries[existingEntryIndex]['points']!) ?? 0);
    }

    int totalPointsWithNewBid = currentTotalPoints + pointsForThisBid;
    if (totalPointsWithNewBid > walletBalance) {
      _showMessage(
        'Insufficient wallet balance to place these bids.',
        isError: true,
      );
      return;
    }

    setState(() {
      if (existingEntryIndex != -1) {
        addedEntries[existingEntryIndex]['points'] = pointsForThisBid
            .toString();
        _showMessage(
          'Updated points for Digit: $digit, Type: $selectedGameBetType.',
        );
      } else {
        addedEntries.add({
          "digit": digit,
          "points": points,
          "type": selectedGameBetType,
        });
        _showMessage(
          'Added bid: Digit $digit, Points $points, Type $selectedGameBetType.',
        );
      }
      digitController.clear();
      pointsController.clear();
    });
  }

  void _removeEntry(int index) {
    _clearMessage();
    if (_isApiCalling) return;
    setState(() {
      final removedEntry = addedEntries[index];
      addedEntries.removeAt(index);
      _showMessage(
        'Removed bid: Digit ${removedEntry['digit']}, Type ${removedEntry['type']}.',
      );
    });
  }

  int _getTotalPoints() {
    return addedEntries.fold(
      0,
      (sum, item) => sum + (int.tryParse(item['points'] ?? '0') ?? 0),
    );
  }

  void _showConfirmationDialog() {
    _clearMessage();
    if (addedEntries.isEmpty) {
      _showMessage('Please add at least one bid.', isError: true);
      return;
    }

    final List<Map<String, String>> bidsForConfirmation = addedEntries.map((
      bid,
    ) {
      return {
        "digit": bid['digit']!,
        "points": bid['points']!,
        "type": bid['type']!,
        "pana": "",
      };
    }).toList();

    final int totalPointsForConfirmation = bidsForConfirmation.fold(
      0,
      (sum, item) => sum + (int.tryParse(item['points'] ?? '0') ?? 0),
    );

    if (walletBalance < totalPointsForConfirmation) {
      _showMessage(
        'Insufficient wallet balance to place this bid.',
        isError: true,
      );
      return;
    }

    final String formattedDate = DateFormat(
      'dd MMM yyyy, hh:mm a',
    ).format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return BidConfirmationDialog(
          gameTitle: widget.title,
          gameDate: formattedDate,
          bids: bidsForConfirmation,
          totalBids: bidsForConfirmation.length,
          totalBidsAmount: totalPointsForConfirmation,
          walletBalanceBeforeDeduction: walletBalance,
          walletBalanceAfterDeduction:
              (walletBalance - totalPointsForConfirmation).toString(),
          gameId: widget.gameId.toString(),
          gameType: widget.gameCategoryType,
          onConfirm: () async {
            await _placeFinalBids();
          },
        );
      },
    );
  }

  Future<void> _placeFinalBids() async {
    setState(() => _isApiCalling = true);

    final Map<String, String> bidsToSubmit = {};
    int totalPointsForSubmission = 0;

    for (var entry in addedEntries) {
      bidsToSubmit[entry['digit']!] = entry['points']!;
      totalPointsForSubmission += (int.tryParse(entry['points']!) ?? 0);
    }

    if (bidsToSubmit.isEmpty) {
      _showMessage('No bids to submit.', isError: true);
      setState(() => _isApiCalling = false);
      return;
    }

    final result = await _bidService.placeFinalBids(
      gameName: widget.title,
      accessToken: accessToken,
      registerId: registerId,
      deviceId: _deviceId,
      deviceName: _deviceName,
      accountStatus: accountStatus,
      bidAmounts: bidsToSubmit,
      selectedGameType: selectedGameBetType,
      gameId: widget.gameId,
      gameType: widget.gameCategoryType,
      totalBidAmount: totalPointsForSubmission,
    );

    if (!mounted) {
      _isApiCalling = false;
      return;
    }

    setState(() => _isApiCalling = false);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!context.mounted) return;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          if (result['status'] == true) {
            return const BidSuccessDialog();
          } else {
            return BidFailureDialog(errorMessage: result['msg']);
          }
        },
      );

      if (result['status'] && context.mounted) {
        final int newBalance = walletBalance - totalPointsForSubmission;
        setState(() {
          walletBalance = newBalance;
          addedEntries.clear();
          digitController.clear();
          pointsController.clear();
          bidsToSubmit.clear();
        });
        await _bidService.updateWalletBalance(newBalance);
        _showMessage('Bids submitted successfully!');
      } else {
        _showMessage(result['msg'] ?? "Bid failed.", isError: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        toolbarHeight: 64,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: _brand,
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
        titleSpacing: 5,
        title: Text(
          widget.title,
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _WalletPill(balanceText: userController.walletBalance.value),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // INPUT CARD
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: _border),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Column(
                      children: [
                        _row(
                          label: "Select Game Type",
                          child: _buildBetTypeSelector(widget.selectionStatus),
                        ),
                        const SizedBox(height: 12),
                        _row(
                          label: "Enter Single Digit",
                          child: _buildDigitInputField(),
                        ),
                        const SizedBox(height: 6),
                        _quickDigitRow(),
                        const SizedBox(height: 12),
                        _row(
                          label: "Enter Amount",
                          child: _buildAmountField(pointsController, "Amount"),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isApiCalling
                                  ? Colors.grey
                                  : _brand,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _isApiCalling ? null : _addEntry,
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

                const SizedBox(height: 4),
                if (addedEntries.isNotEmpty) _listHeader(),

                Expanded(
                  child: addedEntries.isEmpty
                      ? const Center(
                          child: Text(
                            "No data added yet",
                            style: TextStyle(color: _softGrey),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          itemCount: addedEntries.length,
                          itemBuilder: (_, index) =>
                              _entryRow(addedEntries[index], index),
                        ),
                ),
                if (addedEntries.isNotEmpty) _buildBottomBar(),
              ],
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

  /* ---------------------- UI HELPERS ---------------------- */

  Widget _row({required String label, required Widget child}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(flex: 3, child: child),
      ],
    );
  }

  Widget _buildBetTypeSelector(bool selectionStatus) {
    final List<String> options = selectionStatus
        ? ['Open', 'Close']
        : ['Close'];
    if (!options.contains(selectedGameBetType)) {
      selectedGameBetType = options.first;
    }

    return Wrap(
      spacing: 10,
      children: options.map((opt) {
        final selected = selectedGameBetType == opt;
        return ChoiceChip(
          label: Text(
            opt,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : Colors.black87,
            ),
          ),
          selected: selected,
          onSelected: _isApiCalling
              ? null
              : (_) {
                  setState(() {
                    selectedGameBetType = opt;
                    _clearMessage();
                  });
                },
          selectedColor: _brand,
          backgroundColor: const Color(0xFFF2F3F7),
          side: BorderSide(color: selected ? _brand : _border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDigitInputField() {
    return SizedBox(
      height: 44,
      child: TextFormField(
        controller: digitController,
        cursorColor: _brand,
        keyboardType: TextInputType.number,
        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        inputFormatters: [
          LengthLimitingTextInputFormatter(1),
          FilteringTextInputFormatter.digitsOnly,
        ],
        onTap: _clearMessage,
        enabled: !_isApiCalling,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.tag_rounded, size: 18),
          hintText: "Digit (0-9)",
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 0,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _brand, width: 2),
          ),
        ),
      ),
    );
  }

  Widget _quickDigitRow() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: digitOptions.map((d) {
          final selected = digitController.text == d;
          return InkWell(
            onTap: _isApiCalling
                ? null
                : () {
                    setState(() {
                      digitController.text = d;
                      _isDigitSuggestionsVisible = false;
                    });
                  },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: selected ? _brand : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: selected ? _brand : _border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0F000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                d,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAmountField(TextEditingController controller, String hint) {
    return SizedBox(
      height: 44,
      child: TextFormField(
        controller: controller,
        cursorColor: _brand,
        keyboardType: TextInputType.number,
        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onTap: _clearMessage,
        enabled: !_isApiCalling,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.currency_rupee, size: 18),
          hintText: hint,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 0,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _brand, width: 2),
          ),
        ),
      ),
    );
  }

  Widget _listHeader() {
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(color: Colors.white),
      child: Row(
        children: [
          _hCell("Digit"),
          _hCell("Amount"),
          _hCell("Game Type"),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _hCell(String t) => Expanded(
    child: Text(
      t,
      style: GoogleFonts.poppins(
        fontWeight: FontWeight.w800,
        color: Colors.black87,
      ),
    ),
  );

  Widget _entryRow(Map<String, String> entry, int index) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(10),
      ),
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(entry['digit']!, style: GoogleFonts.poppins())),
          Expanded(child: Text(entry['points']!, style: GoogleFonts.poppins())),
          Expanded(child: Text(entry['type']!, style: GoogleFonts.poppins())),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _isApiCalling ? null : () => _removeEntry(index),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    int totalBids = addedEntries.length;
    int totalPoints = _getTotalPoints();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        children: [
          _footerStat("Bids", '$totalBids'),
          const SizedBox(width: 22),
          _footerStat("Points", '$totalPoints'),
          const Spacer(),
          ElevatedButton(
            onPressed: (_isApiCalling || addedEntries.isEmpty)
                ? null
                : _showConfirmationDialog,
            style: ElevatedButton.styleFrom(
              backgroundColor: (_isApiCalling || addedEntries.isEmpty)
                  ? Colors.grey
                  : _brand,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            child: _isApiCalling
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(
                    'SUBMIT',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _footerStat(String k, String v) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: GoogleFonts.poppins(fontSize: 13, color: _softGrey)),
        Text(
          v,
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}

/* ---------- Small widgets ---------- */

class _WalletPill extends StatelessWidget {
  final String balanceText;
  const _WalletPill({required this.balanceText});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FA),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Color(0xFFE8EAF0)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_rounded,
            size: 18,
            color: Colors.black87,
          ),
          const SizedBox(width: 6),
          Text(
            balanceText,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
