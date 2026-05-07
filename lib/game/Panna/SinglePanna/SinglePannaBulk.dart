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

import '../../../BidService.dart';
import '../../../Helper/UserController.dart';
import '../../../components/AnimatedMessageBar.dart';
import '../../../components/BidConfirmationDialog.dart';
import '../../../components/BidFailureDialog.dart';
import '../../../components/BidSuccessDialog.dart';
import '../../../ulits/Constents.dart';

enum PattiDayType { open, close }

class SinglePannaBulkBoardScreen extends StatefulWidget {
  final String title;
  final int gameId;
  final String gameName;
  final String gameType; // e.g. "singlePana"
  final bool selectionStatus;

  const SinglePannaBulkBoardScreen({
    Key? key,
    required this.title,
    required this.gameId,
    required this.gameName,
    required this.gameType,
    required this.selectionStatus,
  }) : super(key: key);

  @override
  State<SinglePannaBulkBoardScreen> createState() =>
      _SinglePannaBulkBoardScreenState();
}

class _SinglePannaBulkBoardScreenState
    extends State<SinglePannaBulkBoardScreen> {
  // UI state
  PattiDayType _selectedPattiDayType = PattiDayType.close;
  late String _selectedGameTypeLabel; // "Open"/"Close"

  final TextEditingController _pointsController = TextEditingController();
  bool _isApiCalling = false;

  /// pana -> {"points": "...", "dayType": "OPEN"/"CLOSE"}
  final Map<String, Map<String, String>> _bids = {};

  // storage / user
  final GetStorage _storage = GetStorage();
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  String _accessToken = '';
  String _registerId = '';
  bool _accountStatus = false;
  int _walletBalance = 0;

  // device
  final String _deviceId =
      GetStorage().read('deviceId') ?? 'test_device_id_flutter';
  final String _deviceName =
      GetStorage().read('deviceName') ?? 'test_device_name_flutter';

  // message bar
  String? _messageToShow;
  bool _isErrorForMessage = false;
  Key _messageBarKey = UniqueKey();
  Timer? _msgTimer;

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

    if (widget.selectionStatus) {
      _selectedPattiDayType = PattiDayType.open;
      _selectedGameTypeLabel = 'Open';
    } else {
      _selectedPattiDayType = PattiDayType.close;
      _selectedGameTypeLabel = 'Close';
    }

    _accessToken = _storage.read('accessToken') ?? '';
    _registerId = _storage.read('registerId') ?? '';
    _accountStatus = userController.accountStatus.value;

    final num? bal = num.tryParse(userController.walletBalance.value);
    _walletBalance = bal?.toInt() ?? 0;

    _storage.listenKey('walletBalance', (value) {
      final int newBal = int.tryParse(value?.toString() ?? '0') ?? 0;
      if (mounted) setState(() => _walletBalance = newBal);
    });
  }

  @override
  void dispose() {
    _pointsController.dispose();
    _msgTimer?.cancel();
    super.dispose();
  }

  // -------------------- helpers: messages --------------------
  void _showMessage(String msg, {bool isError = false}) {
    _msgTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _messageToShow = msg;
      _isErrorForMessage = isError;
      _messageBarKey = UniqueKey();
    });
    _msgTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _messageToShow = null);
    });
  }

  void _clearMessage() {
    if (!mounted) return;
    if (_messageToShow != null) setState(() => _messageToShow = null);
  }

  // -------------------- API: bulk add on number tap --------------------
  Future<void> _onNumberPressed(String digit) async {
    _clearMessage();
    if (_isApiCalling) return;

    final ptsStr = _pointsController.text.trim();
    final int? pts = int.tryParse(ptsStr);
    if (pts == null || pts < 10 || pts > 1000) {
      _showMessage('Points must be between 10 and 1000.', isError: true);
      return;
    }
    if (_walletBalance != 0 && pts > _walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    setState(() => _isApiCalling = true);

    final String requestSessionType = _selectedPattiDayType == PattiDayType.open
        ? 'open'
        : 'close';

    late final Uri url;
    if (widget.title.toLowerCase().contains('single')) {
      url = Uri.parse('${Constant.apiEndpoint}single-pana-bulk');
    } else {
      url = Uri.parse('${Constant.apiEndpoint}double-pana-bulk');
    }

    final headers = {
      'deviceId': _deviceId,
      'deviceName': _deviceName,
      'accessStatus': _accountStatus ? '1' : '0',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_accessToken',
    };

    final body = jsonEncode({
      "game_id": widget.gameId,
      "register_id": _registerId,
      "session_type": requestSessionType, // open/close (lowercase for this API)
      "digit": digit,
      "amount": pts,
    });

    try {
      final res = await http.post(url, headers: headers, body: body);
      final Map<String, dynamic> jsonBody =
          json.decode(res.body) as Map<String, dynamic>;

      log('Bulk Resp: $jsonBody', name: 'SinglePannaBulk');

      if (res.statusCode == 200 && jsonBody['status'] == true) {
        final List info = (jsonBody['info'] as List?) ?? const [];
        if (info.isEmpty) {
          _showMessage('No panas returned for this digit.', isError: true);
        } else {
          setState(() {
            for (final it in info) {
              final pana = '${it['pana']}';
              final amount = '${it['amount']}';
              final rawSession =
                  (it['sessionType'] ??
                          it['session_type'] ??
                          requestSessionType)
                      .toString()
                      .trim();
              final sessionUpper =
                  (rawSession.isEmpty ? requestSessionType : rawSession)
                      .toUpperCase(); // OPEN/CLOSE
              _bids[pana] = {"points": amount, "dayType": sessionUpper};
            }
          });
          _showMessage('${info.length} bids for digit $digit added!');
        }
      } else {
        _showMessage(
          jsonBody['msg']?.toString() ?? 'Failed to add bulk bids.',
          isError: true,
        );
      }
    } catch (e) {
      _showMessage('Network error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isApiCalling = false);
    }
  }

  // -------------------- submit flow --------------------
  int _getTotalPoints() => _bids.values.fold(
    0,
    (s, m) => s + (int.tryParse(m['points'] ?? '0') ?? 0),
  );

  void _removeBid(String pana) {
    _clearMessage();
    if (_isApiCalling) return;
    setState(() => _bids.remove(pana));
    _showMessage('Bid for Pana $pana removed.');
  }

  void _showConfirmationDialogAndSubmitBids() {
    _clearMessage();
    if (_isApiCalling) return;

    if (_bids.isEmpty) {
      _showMessage('No bids to submit.', isError: true);
      return;
    }

    final total = _getTotalPoints();
    if (total > _walletBalance) {
      _showMessage('Insufficient wallet balance.', isError: true);
      return;
    }

    final bidsForDialog = _bids.entries.map((e) {
      final pana = e.key;
      final m = e.value;
      final type =
          (m['dayType'] ??
                  (_selectedPattiDayType == PattiDayType.open
                      ? 'OPEN'
                      : 'CLOSE'))
              .toString()
              .toUpperCase();
      return {
        "digit": pana,
        "points": m['points']!,
        "type": type,
        "pana": pana,
      };
    }).toList();

    final String formattedDate = DateFormat(
      'dd MMM yyyy, hh:mm a',
    ).format(DateTime.now());

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BidConfirmationDialog(
        gameTitle: '${widget.gameName} ${widget.title}',
        gameDate: formattedDate,
        bids: bidsForDialog,
        totalBids: _bids.length,
        totalBidsAmount: total,
        walletBalanceBeforeDeduction: _walletBalance,
        walletBalanceAfterDeduction: (_walletBalance - total).toString(),
        gameId: widget.gameId.toString(),
        gameType: widget.gameType,
        onConfirm: () async {
          if (!mounted) return;
          setState(() => _isApiCalling = true);
          try {
            final ok = await _placeFinalBidsSplitBySession();
            if (!mounted) return;
            if (ok) {
              await showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => const BidSuccessDialog(),
              );
              setState(() => _bids.clear());
            } else {
              await showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => BidFailureDialog(
                  errorMessage:
                      "Some or all bids failed to submit. Please try again.",
                ),
              );
            }
          } finally {
            if (mounted) setState(() => _isApiCalling = false);
          }
        },
      ),
    );
  }

  /// Split by bid dayType and send OPEN/CLOSE batches
  Future<bool> _placeFinalBidsSplitBySession() async {
    if (_accessToken.isEmpty || _registerId.isEmpty) {
      _showMessage('Authentication error. Please log in again.', isError: true);
      return false;
    }
    if (_bids.isEmpty) {
      _showMessage('No bids to submit.', isError: true);
      return false;
    }

    final Map<String, String> openMap = {};
    final Map<String, String> closeMap = {};
    _bids.forEach((pana, data) {
      final pts = data['points'] ?? '0';
      final type = (data['dayType'] ?? '').toUpperCase();
      if (type == 'OPEN') {
        openMap[pana] = pts;
      } else {
        closeMap[pana] = pts;
      }
    });

    if (openMap.isEmpty && closeMap.isEmpty) {
      _showMessage('No valid bids to submit.', isError: true);
      return false;
    }

    final svc = BidService(_storage);
    int totalDeducted = 0;

    Future<bool> sendBatch(String session, Map<String, String> map) async {
      if (map.isEmpty) return true;
      final int sum = map.values.fold<int>(
        0,
        (s, v) => s + (int.tryParse(v) ?? 0),
      );
      final result = await svc.placeFinalBids(
        gameName: widget.gameName,
        accessToken: _accessToken,
        registerId: _registerId,
        deviceId: _deviceId,
        deviceName: _deviceName,
        accountStatus: _accountStatus,
        bidAmounts: map,
        selectedGameType: session, // OPEN / CLOSE
        gameId: widget.gameId,
        gameType: widget.gameType,
        totalBidAmount: sum,
      );
      if (result['status'] == true) {
        totalDeducted += sum;
        return true;
      } else {
        final msg = result['msg']?.toString() ?? 'Submission failed.';
        _showMessage('$session bids failed: $msg', isError: true);
        return false;
      }
    }

    final okOpen = await sendBatch('OPEN', openMap);
    final okClose = await sendBatch('CLOSE', closeMap);

    final allOk = okOpen && okClose;
    if (allOk && totalDeducted > 0) {
      final newBal = _walletBalance - totalDeducted;
      await svc.updateWalletBalance(newBal);
      if (mounted) setState(() => _walletBalance = newBal);
      _showMessage('All bids submitted successfully!');
    }
    return allOk;
  }

  // -------------------- UI --------------------
  Widget _buildNumberPad() {
    const numbers = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: numbers.map((n) {
        final disabled = _isApiCalling;
        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: disabled ? null : () => _onNumberPressed(n),
          child: Container(
            width: 64,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: disabled ? Colors.grey : _primary,
              borderRadius: BorderRadius.circular(16),
              boxShadow: disabled
                  ? []
                  : [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
            ),
            child: Text(
              n,
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _bidRow(String pana, String points, String type) {
    final t =
        (type.isEmpty
                ? (_selectedPattiDayType == PattiDayType.open
                      ? 'OPEN'
                      : 'CLOSE')
                : type)
            .toUpperCase();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: _border),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        title: Row(
          children: [
            Expanded(
              child: Text(
                pana,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              child: Text(
                points,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _TypeChip(text: t, color: _primary),
              ),
            ),
            IconButton(
              icon: Icon(Icons.delete_outline, color: _primary),
              onPressed: _isApiCalling ? null : () => _removeBid(pana),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final totalBids = _bids.length;
    final totalPoints = _getTotalPoints();

    return Container(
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
              onPressed: _isApiCalling
                  ? null
                  : _showConfirmationDialogAndSubmitBids,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.selectionStatus
        ? const ['Open', 'Close']
        : const ['Close'];

    // keep selection valid
    if (!options.contains(_selectedGameTypeLabel)) {
      _selectedGameTypeLabel = options.first;
      _selectedPattiDayType = _selectedGameTypeLabel == 'Open'
          ? PattiDayType.open
          : PattiDayType.close;
    }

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
              amountRx: userController.walletBalance,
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
                _Card(
                  radius: _radius,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select Game Type',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _SegmentedPills(
                          options: options,
                          selected: _selectedGameTypeLabel,
                          primary: _primary,
                          disabled: widget.selectionStatus
                              ? const {}
                              : const {'Open'},
                          onChanged: (v) {
                            setState(() {
                              _selectedGameTypeLabel = v;
                              _selectedPattiDayType = v == 'Open'
                                  ? PattiDayType.open
                                  : PattiDayType.close;
                            });
                          },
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
                        const SizedBox(height: 18),
                        Center(
                          child: _isApiCalling
                              ? const CircularProgressIndicator(
                                  color: Colors.orange,
                                )
                              : _buildNumberPad(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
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
                                'Pana',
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
                              'No bids placed yet. Tap a number!',
                              style: GoogleFonts.poppins(color: _muted),
                            ),
                          )
                        else
                          ..._bids.entries.map((e) {
                            final pana = e.key;
                            final m = e.value;
                            final type =
                                (m['dayType'] ??
                                        (_selectedPattiDayType ==
                                                PattiDayType.open
                                            ? 'OPEN'
                                            : 'CLOSE'))
                                    .toString();
                            return _bidRow(pana, m['points']!, type);
                          }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // sticky bottom
            if (_bids.isNotEmpty)
              Positioned(left: 0, right: 0, bottom: 0, child: _bottomBar()),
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

// ---------------- Reusable UI pieces ----------------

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

class _SegmentedPills extends StatelessWidget {
  final List<String> options;
  final String selected;
  final void Function(String) onChanged;
  final Set<String> disabled;
  final Color primary;

  const _SegmentedPills({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.primary,
    this.disabled = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: options.map((o) {
        final isSelected = o == selected;
        final isDisabled = disabled.contains(o);
        return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: isDisabled ? null : () => onChanged(o),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? primary : const Color(0xFFF2F4F7),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSelected)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(Icons.check, size: 16, color: Colors.white),
                    ),
                  Text(
                    o,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      color: isDisabled
                          ? Colors.grey
                          : (isSelected ? Colors.white : Colors.black),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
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
