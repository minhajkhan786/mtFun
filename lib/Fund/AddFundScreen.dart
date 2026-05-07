import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:math' hide log;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pay_upi/flutter_pay_upi_manager.dart';
import 'package:flutter_pay_upi/model/upi_app_model.dart';
import 'package:flutter_pay_upi/model/upi_response.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import '../Helper/TranslationHelper.dart';
import '../Helper/UserController.dart';
import '../components/PaymentFailtureDialogue.dart';
import '../components/PaymentSuccessDialogs.dart';
import '../ulits/Constents.dart';

class AddFundScreen extends StatefulWidget {
  const AddFundScreen({super.key});
  @override
  State<AddFundScreen> createState() => _AddFundScreenState();
}

class _AddFundScreenState extends State<AddFundScreen>
    with WidgetsBindingObserver {
  final UserController userController = Get.find<UserController>();

  final TextEditingController amountController = TextEditingController();
  final Random _random = Random();
  final Map<String, String> _translationCache = {};
  final String currentLangCode = (GetStorage().read('language') ?? 'en')
      .toString();

  // Base API
  final String _apiBaseUrl = Constant.apiEndpoint;

  // UPI payee details (comes from controller)
  String _upiPayeeVPA = '';
  String _upiPayeeName = '';
  static const String _merchantCode = "";

  bool _isProcessingPayment = false;
  int _currentTransactionAmount = 0;
  String _currentTransactionId = '';
  String _currentPaymentMethodType = '';

  List<UpiApp> _apps = [];

  // ---- pre-create values from server (must be set BEFORE UPI launch)
  String _prePaymentHash = '';
  int _preTimestamp = 0;
  int _preRemark = 0;
  String _preHashKey = '';
  String _preDepositType = '';

  Timer? _walletTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    userController.fetchAndUpdateUserDetails();
    userController.fetchAndUpdateFeeSettings();

    _upiPayeeVPA = userController.gpayUpiId.value;
    _upiPayeeName = userController.accountHolderName.value;

    _fetchUpiApps();
    _startWalletAutoRefresh();
  }

  @override
  void dispose() {
    amountController.dispose();
    _stopWalletAutoRefresh();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      userController.fetchAndUpdateUserDetails();
      _startWalletAutoRefresh();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopWalletAutoRefresh();
    }
  }

  void _startWalletAutoRefresh({
    Duration interval = const Duration(seconds: 3),
  }) {
    _walletTimer?.cancel();
    _walletTimer = Timer.periodic(interval, (_) async {
      await userController.fetchAndUpdateUserDetails();
    });
    log('▶️ AddFundScreen wallet auto-refresh started');
  }

  void _stopWalletAutoRefresh() {
    _walletTimer?.cancel();
    _walletTimer = null;
    log('⏹ AddFundScreen wallet auto-refresh stopped');
  }

  String _url(String path) {
    final base = _apiBaseUrl.endsWith('/') ? _apiBaseUrl : '$_apiBaseUrl/';
    final p = path.startsWith('/') ? path.substring(1) : path;
    return '$base$p';
  }

  Future<String> _t(String text) async {
    if (_translationCache.containsKey(text)) return _translationCache[text]!;
    final t = await TranslationHelper.translate(text, currentLangCode);
    if (mounted) _translationCache[text] = t;
    return t;
  }

  // ---------- Dialog helpers ----------
  Future<void> _showSuccessDialog(String message) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PaymentSuccessDialog(message: message),
    );
  }

  Future<void> _showFailureDialog(String message) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PaymentFailtureDialog(message: message),
    );
  }

  Map<String, String> _buildHeaders() {
    final deviceId = (GetStorage().read('deviceId') ?? '').toString();
    final deviceName = (GetStorage().read('deviceName') ?? '').toString();
    final accessTok = (userController.accessToken.value).toString();
    return {
      'Authorization': 'Bearer $accessTok',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'deviceId': deviceId,
      'deviceName': deviceName,
      'accessStatus': '1',
    };
  }

  String _mapDepositType(String appName) {
    final name = appName.toLowerCase();
    if (name.contains('google') || name.contains('gpay')) return 'googlePay';
    if (name.contains('phonepe')) return 'phonePe';
    if (name.contains('paytm')) return 'paytm';
    return 'bank';
  }

  Future<Map<String, dynamic>> _postJsonSafe(
    String path,
    Map<String, dynamic> body,
  ) async {
    final uri = Uri.parse(_url(path));
    final res = await http.post(
      uri,
      headers: _buildHeaders(),
      body: json.encode(body),
    );

    Map<String, dynamic> out;
    try {
      final decoded = json.decode(res.body);
      out = decoded is Map<String, dynamic>
          ? decoded
          : {'status': false, 'msg': 'Invalid response format'};
    } catch (_) {
      out = {'status': false, 'msg': res.body.trim()};
    }
    out['_statusCode'] = res.statusCode;
    return out;
  }

  // ---------- UPI ----------
  void _fetchUpiApps() async {
    try {
      final apps = await FlutterPayUpiManager.getListOfAndroidUpiApps();
      log('UPI apps: ${apps.map((a) => a.name).toList()}');
      if (mounted) setState(() => _apps = apps);
    } catch (e) {
      log('Failed to load UPI apps: $e');
    }
  }

  /// amount + txn prepare (CTA & app-tap दोनों use करेंगे)
  Future<bool> _prepareTxnFromEnteredAmount() async {
    final raw = amountController.text.trim();

    if (raw.isEmpty) {
      await _showFailureDialog(await _t("Please enter an amount."));
      return false;
    }

    final int? amt = int.tryParse(raw);
    final int minFromServer =
        (double.tryParse(userController.minDeposit.value)?.toInt()) ?? 0;
    final int effectiveMin = minFromServer <= 0 ? 1 : minFromServer;

    if (amt == null || amt < effectiveMin) {
      await _showFailureDialog(
        await _t("Please enter a valid amount (min ₹$effectiveMin)."),
      );
      return false;
    }

    setState(() {
      _currentTransactionAmount = amt;
      _currentTransactionId =
          '${DateTime.now().millisecondsSinceEpoch}'
          '${_random.nextInt(9999).toString().padLeft(4, '0')}';
      // हम create/add दोनों में यही भेजेंगे:
      _preHashKey = _currentTransactionId;
    });

    return true;
  }

  /// Validate UPI payee
  bool _validateUpiPayee() {
    _upiPayeeVPA = userController.gpayUpiId.value.trim().toLowerCase();
    _upiPayeeName = userController.accountHolderName.value.trim();
    if (_upiPayeeVPA.isEmpty || _upiPayeeName.isEmpty) return false;
    final vpaOk = RegExp(
      r'^[a-z0-9.\-_]{3,}@[a-z]{3,}$',
    ).hasMatch(_upiPayeeVPA);
    return vpaOk;
  }

  String _amountForUpi(int amt) => amt.toDouble().toStringAsFixed(2);

  Future<void> _validateAndPreparePayment() async {
    FocusScope.of(context).unfocus();
    if (mounted) setState(() => _isProcessingPayment = true);

    // 1) validate amount & prepare txn
    final ok = await _prepareTxnFromEnteredAmount();
    if (!ok) {
      if (mounted) setState(() => _isProcessingPayment = false);
      return;
    }

    // 2) ensure UPI apps
    if (_apps.isEmpty) {
      await _showFailureDialog(
        await _t("No UPI apps found. Please install a UPI app to proceed."),
      );
      if (mounted) setState(() => _isProcessingPayment = false);
      return;
    }

    // overlay हटाओ ताकि bottomSheet tap हो सके
    if (mounted) setState(() => _isProcessingPayment = false);
    _showUpiAppSelectionSheet();
  }

  void _showUpiAppSelectionSheet() {
    showModalBottomSheet(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      backgroundColor: Colors.white,
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Select UPI App',
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              GridView.builder(
                itemCount: _apps.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: .9,
                ),
                itemBuilder: (_, i) {
                  final app = _apps[i];
                  final name = app.name ?? 'UPI App';
                  return InkWell(
                    onTap: () async {
                      Navigator.pop(context);
                      if (_isProcessingPayment) return;
                      setState(() => _isProcessingPayment = true);

                      _currentPaymentMethodType = name;
                      _preDepositType = _mapDepositType(name);

                      if (!_validateUpiPayee()) {
                        await _showFailureDialog(
                          'UPI payee details not configured or invalid.',
                        );
                        if (mounted)
                          setState(() => _isProcessingPayment = false);
                        return;
                      }

                      // 1) CREATE API पहले
                      final created = await _createFundRequest();
                      if (!created) {
                        if (mounted)
                          setState(() => _isProcessingPayment = false);
                        return;
                      }

                      // 2) फिर UPI launch
                      await _launchUpiWithApp(app);
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 48,
                          width: 48,
                          child: app.icon != null
                              ? Image.memory(app.icon!)
                              : const Icon(Icons.payment, size: 48),
                        ),
                        const SizedBox(height: 6),
                        Text(name, textAlign: TextAlign.center, maxLines: 2),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Direct tap on horizontal app-strip
  Future<void> _onAppTap(UpiApp app) async {
    if (_isProcessingPayment) return;

    // 1) amount check
    final ok = await _prepareTxnFromEnteredAmount();
    if (!ok) return;

    _currentPaymentMethodType = (app.name ?? '').toString();
    _preDepositType = _mapDepositType(_currentPaymentMethodType);

    // 2) payee check
    if (!_validateUpiPayee()) {
      await _showFailureDialog('UPI payee details not configured or invalid.');
      return;
    }

    setState(() => _isProcessingPayment = true);

    // 3) CREATE API पहले
    final created = await _createFundRequest();
    if (!created) {
      if (mounted) setState(() => _isProcessingPayment = false);
      return;
    }

    // 4) फिर launch
    await _launchUpiWithApp(app);
  }

  /// deposit-create-upi-fund-request
  Future<bool> _createFundRequest() async {
    try {
      final body = {
        "registerId": userController.registerId.value,
        "depositType": _preDepositType, // in: googlePay, phonePe, paytm, bank
        "amount": _currentTransactionAmount,
        "hashKey": _preHashKey, // हमारी unique txn key
      };

      final res = await _postJsonSafe('deposit-create-upi-fund-request', body);

      if (res['status'] == true) {
        final infoRaw = res['info'];
        final Map<String, dynamic> info = (infoRaw is Map)
            ? Map<String, dynamic>.from(infoRaw as Map)
            : <String, dynamic>{};

        _prePaymentHash = (info['paymentHash'] ?? '').toString();
        _preRemark = (info['remark'] is num)
            ? (info['remark'] as num).toInt()
            : int.tryParse((info['remark'] ?? '0').toString()) ?? 0;
        _preTimestamp = (info['timestamp'] is num)
            ? (info['timestamp'] as num).toInt()
            : int.tryParse((info['timestamp'] ?? '0').toString()) ?? 0;

        if (_prePaymentHash.isEmpty || _preTimestamp == 0) {
          await _showFailureDialog(
            'Invalid server response (missing paymentHash/timestamp).',
          );
          return false;
        }
        return true;
      } else {
        await _showFailureDialog(
          res['msg']?.toString() ??
              'Failed to create fund request (HTTP ${res['_statusCode']}).',
        );
        return false;
      }
    } catch (e) {
      await _showFailureDialog('Create request failed: $e');
      return false;
    }
  }

  Future<void> _launchUpiWithApp(UpiApp app) async {
    try {
      FlutterPayUpiManager.startPayment(
        paymentApp: app.app!,
        payeeVpa: _upiPayeeVPA,
        payeeName: _upiPayeeName,
        transactionId: _currentTransactionId,
        payeeMerchantCode: _merchantCode,
        description: "Add funds",
        amount: _amountForUpi(_currentTransactionAmount),
        response: (UpiResponse upiResponse, String rawResponse) async {
          log('UPI status: ${upiResponse.status} | $rawResponse');
          if (!mounted) return;

          if ((upiResponse.status ?? '').toLowerCase() == 'success') {
            await _finalizeAfterUpiSuccess();
          } else {
            setState(() {
              _isProcessingPayment = false;
              _currentPaymentMethodType = '';
            });
            await _showFailureDialog('Payment failed or cancelled.');
          }
        },
        error: (String errorMessage) async {
          if (!mounted) return;
          setState(() {
            _isProcessingPayment = false;
            _currentPaymentMethodType = '';
          });
          await _showFailureDialog(
            'An error occurred during UPI payment: $errorMessage',
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = false;
        _currentPaymentMethodType = '';
      });
      await _showFailureDialog('Failed to launch UPI app.');
    }
  }

  /// add-upi-deposit-fund-request (UPI success के बाद) — uses PRE values
  Future<void> _finalizeAfterUpiSuccess() async {
    try {
      final addBody = {
        "registerId": userController.registerId.value,
        "depositType": _preDepositType,
        "amount": _currentTransactionAmount,
        "hashKey": _preHashKey,
        "timestamp": _preTimestamp.toString(),
        "paymentHash": _prePaymentHash,
        "remark": _preRemark,
      };

      final addJson = await _postJsonSafe(
        'add-upi-deposit-fund-request',
        addBody,
      );

      if (addJson['status'] == true) {
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
            _currentPaymentMethodType = '';
          });
        }
        await userController.fetchAndUpdateUserDetails();
        _softPollBalance(times: 3);
        amountController.clear();

        await _showSuccessDialog(
          addJson['msg']?.toString() ?? 'Deposit successful and updated.',
        );
      } else {
        await _showFailureDialog(
          addJson['msg']?.toString() ?? 'Failed to add deposit fund.',
        );
        if (mounted) {
          setState(() {
            _isProcessingPayment = false;
            _currentPaymentMethodType = '';
          });
        }
      }
    } catch (e) {
      await _showFailureDialog("Finalize failed: ${e.toString()}");
      if (mounted) {
        setState(() {
          _isProcessingPayment = false;
          _currentPaymentMethodType = '';
        });
      }
    }
  }

  Future<void> _softPollBalance({int times = 3}) async {
    for (var i = 0; i < times; i++) {
      await Future.delayed(const Duration(seconds: 2));
      await userController.fetchAndUpdateUserDetails();
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    const Color brandRed = Color(0xFFE74C3C);
    const Color surface = Color(0xFFF9F9FB);
    const Color orange = Color(0xFFFF9800);

    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: surface,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: brandRed,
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
        title: const Text(
          'Add Fund',
          style: TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Stack(
          children: [
            GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    // balance
                    _BalanceCard(
                      orange: orange,
                      userController: userController,
                    ),
                    const SizedBox(height: 16),

                    // Amount
                    Text(
                      "Enter Amount",
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _AmountPill(controller: amountController, orange: orange),
                    const SizedBox(height: 8),

                    // quick chips
                    _QuickChipsRow(
                      values: const [200, 500, 1000, 2000],
                      onPick: (v) => amountController.text = v.toString(),
                    ),

                    const SizedBox(height: 18),

                    // upi apps strip
                    if (_apps.isNotEmpty)
                      _AppsStrip(apps: _apps, onTap: _onAppTap),

                    const SizedBox(height: 12),

                    // buttons
                    _WideBtn(
                      text: "ADD POINT - UPI",
                      onPressed: _isProcessingPayment
                          ? null
                          : _validateAndPreparePayment,
                      color: brandRed,
                      filled: true,
                    ),

                    const SizedBox(height: 20),
                    Text(
                      "Note: Minimum deposit ₹${userController.minDeposit.value.isEmpty ? '1' : userController.minDeposit.value}. Use only your own UPI for quick auto-credit.",
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // overlay loader
            if (_isProcessingPayment)
              Positioned.fill(
                child: AbsorbPointer(
                  absorbing: true,
                  child: Container(
                    color: Colors.black.withOpacity(.15),
                    child: const Center(
                      child: CircularProgressIndicator(color: Colors.red),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------- Small UI widgets ----------

class _BalanceCard extends StatelessWidget {
  final Color orange;
  final UserController userController;
  const _BalanceCard({required this.orange, required this.userController});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          const SizedBox(height: 30),
          Container(
            height: 48,
            width: double.infinity,
            decoration: const BoxDecoration(color: Colors.black),
            alignment: Alignment.center,
            child: Text(
              "MTFun",
              style: GoogleFonts.poppins(fontSize: 16, color: Colors.white),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 28,
                    color: Color(0xFFE74C3C),
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Obx(
                      () => Text(
                        "₹ ${userController.walletBalance.value}",
                        style: GoogleFonts.poppins(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Current Balance",
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(-10, 0),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: orange,
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountPill extends StatelessWidget {
  final TextEditingController controller;
  final Color orange;
  const _AmountPill({required this.controller, required this.orange});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(40),
        boxShadow: [
          BoxShadow(
            blurRadius: 10,
            color: Colors.black.withOpacity(0.05),
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.red,
            child: const Icon(Icons.currency_rupee, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              cursorColor: orange,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: 'Enter Amount',
                hintStyle: GoogleFonts.poppins(color: Colors.grey),
                border: InputBorder.none,
              ),
              style: GoogleFonts.poppins(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChipsRow extends StatelessWidget {
  final List<int> values;
  final void Function(int value) onPick;
  const _QuickChipsRow({required this.values, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: values
          .map(
            (v) => ActionChip(
              label: Text(
                '₹$v',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
              onPressed: () => onPick(v),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFE0E0E0)),
              elevation: 0,
            ),
          )
          .toList(),
    );
  }
}

class _AppsStrip extends StatelessWidget {
  final List<UpiApp> apps;
  final void Function(UpiApp) onTap;
  const _AppsStrip({required this.apps, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Available UPI Apps',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: apps.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final a = apps[i];
                return InkWell(
                  onTap: () => onTap(a),
                  borderRadius: BorderRadius.circular(32),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: const Color(0xFFF1F1F1),
                        child: SizedBox(
                          height: 28,
                          width: 28,
                          child: a.icon != null
                              ? Image.memory(a.icon!)
                              : const Icon(Icons.payment),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 70,
                        child: Text(
                          a.name ?? 'UPI',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WideBtn extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final Color color;
  final bool filled;
  const _WideBtn({
    required this.text,
    required this.onPressed,
    required this.color,
    required this.filled,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: ElevatedButton(
        onPressed: onPressed,
        style: filled
            ? ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: color,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              )
            : ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: Colors.white,
                foregroundColor: color,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                side: BorderSide(color: color, width: 1.4),
              ),
        child: Text(
          text,
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

// import 'dart:async';
// import 'dart:convert';
// import 'dart:developer';
// import 'dart:math' hide log;
//
// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:flutter_pay_upi/flutter_pay_upi_manager.dart';
// import 'package:flutter_pay_upi/model/upi_app_model.dart';
// import 'package:flutter_pay_upi/model/upi_response.dart';
// import 'package:get/get.dart';
// import 'package:get_storage/get_storage.dart';
// import 'package:google_fonts/google_fonts.dart';
// import 'package:http/http.dart' as http;
//
// import '../Helper/TranslationHelper.dart';
// import '../Helper/UserController.dart';
// import '../components/PaymentFailtureDialogue.dart';
// import '../components/PaymentSuccessDialogs.dart';
// import '../ulits/Constents.dart';
//
// class AddFundScreen extends StatefulWidget {
//   const AddFundScreen({super.key});
//   @override
//   State<AddFundScreen> createState() => _AddFundScreenState();
// }
//
// class _AddFundScreenState extends State<AddFundScreen>
//     with WidgetsBindingObserver {
//   final UserController userController = Get.find<UserController>();
//
//   final TextEditingController amountController = TextEditingController();
//   final Random _random = Random();
//   final Map<String, String> _translationCache = {};
//   final String currentLangCode = (GetStorage().read('language') ?? 'en')
//       .toString();
//
//   // Base API
//   final String _apiBaseUrl = Constant.apiEndpoint;
//
//   // UPI payee details (comes from controller)
//   String _upiPayeeVPA = '';
//   String _upiPayeeName = '';
//   static const String _merchantCode = "";
//
//   bool _isProcessingPayment = false;
//   int _currentTransactionAmount = 0;
//   String _currentTransactionId = '';
//   String _currentPaymentMethodType = '';
//
//   List<UpiApp> _apps = [];
//
//   // local auto-refresh timer for wallet
//   Timer? _walletTimer;
//
//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addObserver(this);
//
//     userController.fetchAndUpdateUserDetails();
//     userController.fetchAndUpdateFeeSettings();
//
//     _upiPayeeVPA = userController.gpayUpiId.value;
//     _upiPayeeName = userController.accountHolderName.value;
//
//     _fetchUpiApps();
//     _startWalletAutoRefresh();
//   }
//
//   @override
//   void dispose() {
//     amountController.dispose();
//     _stopWalletAutoRefresh();
//     WidgetsBinding.instance.removeObserver(this);
//     super.dispose();
//   }
//
//   @override
//   void didChangeAppLifecycleState(AppLifecycleState state) {
//     if (state == AppLifecycleState.resumed) {
//       userController.fetchAndUpdateUserDetails();
//       _startWalletAutoRefresh();
//     } else if (state == AppLifecycleState.paused ||
//         state == AppLifecycleState.inactive) {
//       _stopWalletAutoRefresh();
//     }
//   }
//
//   void _startWalletAutoRefresh({
//     Duration interval = const Duration(seconds: 3),
//   }) {
//     _walletTimer?.cancel();
//     _walletTimer = Timer.periodic(interval, (_) async {
//       await userController.fetchAndUpdateUserDetails();
//     });
//     log('▶️ AddFundScreen wallet auto-refresh started');
//   }
//
//   void _stopWalletAutoRefresh() {
//     _walletTimer?.cancel();
//     _walletTimer = null;
//     log('⏹ AddFundScreen wallet auto-refresh stopped');
//   }
//
//   String _url(String path) {
//     final base = _apiBaseUrl.endsWith('/') ? _apiBaseUrl : '$_apiBaseUrl/';
//     final p = path.startsWith('/') ? path.substring(1) : path;
//     return '$base$p';
//   }
//
//   Future<String> _t(String text) async {
//     if (_translationCache.containsKey(text)) return _translationCache[text]!;
//     final t = await TranslationHelper.translate(text, currentLangCode);
//     if (mounted) _translationCache[text] = t;
//     return t;
//   }
//
//   // ---------- Dialog helpers ----------
//   Future<void> _showSuccessDialog(String message) async {
//     await showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (_) => PaymentSuccessDialog(message: message),
//     );
//   }
//
//   Future<void> _showFailureDialog(String message) async {
//     await showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (_) => PaymentFailtureDialog(message: message),
//     );
//   }
//
//   Map<String, String> _buildHeaders() {
//     final deviceId = (GetStorage().read('deviceId') ?? '').toString();
//     final deviceName = (GetStorage().read('deviceName') ?? '').toString();
//     final accessTok = (userController.accessToken.value).toString();
//     return {
//       'Authorization': 'Bearer $accessTok',
//       'Content-Type': 'application/json; charset=utf-8',
//       'Accept': 'application/json',
//       'deviceId': deviceId,
//       'deviceName': deviceName,
//       'accessStatus': '1',
//     };
//   }
//
//   String _mapDepositType(String appName) {
//     final name = appName.toLowerCase();
//     if (name.contains('google') || name.contains('gpay')) return 'googlePay';
//     if (name.contains('phonepe')) return 'phonePe';
//     if (name.contains('paytm')) return 'paytm';
//     return 'bank';
//   }
//
//   Future<Map<String, dynamic>> _postJsonSafe(
//     String path,
//     Map<String, dynamic> body,
//   ) async {
//     final uri = Uri.parse(_url(path));
//     final res = await http.post(
//       uri,
//       headers: _buildHeaders(),
//       body: json.encode(body),
//     );
//
//     Map<String, dynamic> out;
//     try {
//       final decoded = json.decode(res.body);
//       out = decoded is Map<String, dynamic>
//           ? decoded
//           : {'status': false, 'msg': 'Invalid response format'};
//     } catch (_) {
//       out = {'status': false, 'msg': res.body.trim()};
//     }
//     out['_statusCode'] = res.statusCode;
//     return out;
//   }
//
//   // ---------- UPI ----------
//   void _fetchUpiApps() async {
//     try {
//       final apps = await FlutterPayUpiManager.getListOfAndroidUpiApps();
//       log('UPI apps: ${apps.map((a) => a.name).toList()}');
//       if (mounted) setState(() => _apps = apps);
//     } catch (e) {
//       log('Failed to load UPI apps: $e');
//     }
//   }
//
//   /// Common amount + txn preparation (used by both: CTA button & app-tap)
//   Future<bool> _prepareTxnFromEnteredAmount() async {
//     final raw = amountController.text.trim();
//
//     // Empty / non-numeric
//     if (raw.isEmpty) {
//       await _showFailureDialog(await _t("Please enter an amount."));
//       return false;
//     }
//
//     final int? amt = int.tryParse(raw);
//     final int minFromServer =
//         (double.tryParse(userController.minDeposit.value)?.toInt()) ?? 0;
//     final int effectiveMin = minFromServer <= 0
//         ? 1
//         : minFromServer; // ensure >=1
//
//     if (amt == null || amt < effectiveMin) {
//       await _showFailureDialog(
//         await _t("Please enter a valid amount (min ₹$effectiveMin)."),
//       );
//       return false;
//     }
//
//     // (Optional) you can cap the max here if backend has a limit
//     // const int maxAllowed = 100000;
//     // if (amt > maxAllowed) { ... }
//
//     setState(() {
//       _currentTransactionAmount = amt;
//       _currentTransactionId =
//           '${DateTime.now().millisecondsSinceEpoch}'
//           '${_random.nextInt(9999).toString().padLeft(4, '0')}';
//     });
//
//     return true;
//   }
//
//   /// Validate UPI payee fields quickly
//   bool _validateUpiPayee() {
//     _upiPayeeVPA = userController.gpayUpiId.value.trim().toLowerCase();
//     _upiPayeeName = userController.accountHolderName.value.trim();
//
//     if (_upiPayeeVPA.isEmpty || _upiPayeeName.isEmpty) return false;
//
//     // simple VPA check
//     final vpaOk = RegExp(
//       r'^[a-z0-9.\-_]{3,}@[a-z]{3,}$',
//     ).hasMatch(_upiPayeeVPA);
//     return vpaOk;
//   }
//
//   String _amountForUpi(int amt) => amt.toDouble().toStringAsFixed(2);
//
//   Future<void> _validateAndPreparePayment() async {
//     FocusScope.of(context).unfocus();
//     if (mounted) setState(() => _isProcessingPayment = true);
//
//     // 1) validate amount & prepare txn
//     final ok = await _prepareTxnFromEnteredAmount();
//     if (!ok) {
//       if (mounted) setState(() => _isProcessingPayment = false);
//       return;
//     }
//
//     // 2) ensure UPI apps
//     if (_apps.isEmpty) {
//       await _showFailureDialog(
//         await _t("No UPI apps found. Please install a UPI app to proceed."),
//       );
//       if (mounted) setState(() => _isProcessingPayment = false);
//       return;
//     }
//
//     // 3) open app chooser sheet
//     _showUpiAppSelectionSheet();
//   }
//
//   void _showUpiAppSelectionSheet() {
//     showModalBottomSheet(
//       shape: const RoundedRectangleBorder(
//         borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
//       ),
//       backgroundColor: Colors.white,
//       context: context,
//       builder: (_) => SafeArea(
//         child: Padding(
//           padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Text(
//                 'Select UPI App',
//                 style: GoogleFonts.poppins(
//                   fontSize: 20,
//                   fontWeight: FontWeight.w600,
//                 ),
//               ),
//               const SizedBox(height: 12),
//               GridView.builder(
//                 itemCount: _apps.length,
//                 shrinkWrap: true,
//                 physics: const NeverScrollableScrollPhysics(),
//                 gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
//                   crossAxisCount: 3,
//                   crossAxisSpacing: 16,
//                   mainAxisSpacing: 16,
//                   childAspectRatio: .9,
//                 ),
//                 itemBuilder: (_, i) {
//                   final app = _apps[i];
//                   final name = app.name ?? 'UPI App';
//                   return InkWell(
//                     onTap: () async {
//                       Navigator.pop(context);
//                       _currentPaymentMethodType = name;
//
//                       // ✅ validate payee too before launching
//                       if (!_validateUpiPayee()) {
//                         await _showFailureDialog(
//                           'UPI payee details not configured or invalid.',
//                         );
//                         if (mounted)
//                           setState(() => _isProcessingPayment = false);
//                         return;
//                       }
//
//                       await _launchUpiWithApp(app);
//                     },
//                     child: Column(
//                       mainAxisAlignment: MainAxisAlignment.center,
//                       children: [
//                         SizedBox(
//                           height: 48,
//                           width: 48,
//                           child: app.icon != null
//                               ? Image.memory(app.icon!)
//                               : const Icon(Icons.payment, size: 48),
//                         ),
//                         const SizedBox(height: 6),
//                         Text(name, textAlign: TextAlign.center, maxLines: 2),
//                       ],
//                     ),
//                   );
//                 },
//               ),
//             ],
//           ),
//         ),
//       ),
//     ).whenComplete(() {
//       if (_isProcessingPayment && _currentPaymentMethodType.isEmpty) {
//         if (mounted) setState(() => _isProcessingPayment = false);
//       }
//     });
//   }
//
//   /// Direct tap on horizontal app-strip
//   Future<void> _onAppTap(UpiApp app) async {
//     if (_isProcessingPayment) return;
//
//     // 1) amount check
//     final ok = await _prepareTxnFromEnteredAmount();
//     if (!ok) return;
//
//     // 2) payee check
//     if (!_validateUpiPayee()) {
//       await _showFailureDialog('UPI payee details not configured or invalid.');
//       return;
//     }
//
//     await _launchUpiWithApp(app);
//   }
//
//   Future<void> _launchUpiWithApp(UpiApp app) async {
//     if (!mounted) return;
//     setState(() {
//       _isProcessingPayment = true;
//       _currentPaymentMethodType = (app.name ?? '').toString();
//     });
//
//     try {
//       FlutterPayUpiManager.startPayment(
//         paymentApp: app.app!,
//         payeeVpa: _upiPayeeVPA, // already sanitized
//         payeeName: _upiPayeeName.trim(),
//         transactionId: _currentTransactionId,
//         payeeMerchantCode: _merchantCode,
//         description: "Add funds",
//         // ✅ send as 2-decimal string
//         amount: _amountForUpi(_currentTransactionAmount),
//         response: (UpiResponse upiResponse, String rawResponse) async {
//           log('UPI status: ${upiResponse.status} | $rawResponse');
//           if (!mounted) return;
//           setState(() => _isProcessingPayment = false);
//
//           if ((upiResponse.status ?? '').toLowerCase() == 'success') {
//             await _reportPaymentStatusToBackend(upiResponse);
//           } else {
//             await _showFailureDialog('Payment failed or cancelled.');
//             if (mounted) {
//               setState(() {
//                 _currentPaymentMethodType = '';
//               });
//             }
//           }
//         },
//         error: (String errorMessage) async {
//           log('UPI error: $errorMessage');
//           if (!mounted) return;
//           setState(() {
//             _isProcessingPayment = false;
//             _currentPaymentMethodType = '';
//           });
//           await _showFailureDialog(
//             'An error occurred during UPI payment: $errorMessage',
//           );
//         },
//       );
//     } catch (e) {
//       log('UPI launch error: $e');
//       if (!mounted) return;
//       setState(() {
//         _isProcessingPayment = false;
//         _currentPaymentMethodType = '';
//       });
//       await _showFailureDialog('Failed to launch UPI app.');
//     }
//   }
//
//   Future<void> _reportPaymentStatusToBackend(UpiResponse upiResponse) async {
//     final paymentHashKey =
//         upiResponse.transactionReferenceId ??
//         upiResponse.transactionID ??
//         'default_hash_key';
//
//     final depositType = _mapDepositType(_currentPaymentMethodType);
//
//     final createBody = {
//       "registerId": userController.registerId.value,
//       "depositType": depositType,
//       "amount": _currentTransactionAmount,
//       "hashKey": paymentHashKey,
//     };
//
//     try {
//       final createJson = await _postJsonSafe(
//         'deposit-create-upi-fund-request',
//         createBody,
//       );
//
//       if (createJson['status'] == true) {
//         final infoRaw = createJson['info'];
//         final Map<String, dynamic> info = (infoRaw is Map)
//             ? Map<String, dynamic>.from(infoRaw as Map)
//             : <String, dynamic>{};
//
//         final String paymentHash = (info['paymentHash'] ?? '').toString();
//         final int remark = (info['remark'] is num)
//             ? (info['remark'] as num).toInt()
//             : int.tryParse((info['remark'] ?? '0').toString()) ?? 0;
//         final int timestamp = (info['timestamp'] is num)
//             ? (info['timestamp'] as num).toInt()
//             : int.tryParse((info['timestamp'] ?? '0').toString()) ?? 0;
//
//         if (paymentHash.isEmpty || timestamp == 0) {
//           await _showFailureDialog(
//             'Invalid server response (missing paymentHash/timestamp).',
//           );
//           return;
//         }
//
//         final addBody = {
//           "registerId": userController.registerId.value,
//           "depositType": depositType,
//           "amount": _currentTransactionAmount,
//           "hashKey": paymentHashKey,
//           "timestamp": timestamp,
//           "paymentHash": paymentHash,
//           "remark": remark,
//         };
//
//         final addJson = await _postJsonSafe(
//           'add-upi-deposit-fund-request',
//           addBody,
//         );
//
//         if (addJson['status'] == true) {
//           if (mounted) {
//             setState(() {
//               _isProcessingPayment = false;
//               _currentPaymentMethodType = '';
//             });
//           }
//           await userController.fetchAndUpdateUserDetails();
//           _softPollBalance(times: 3);
//
//           amountController.clear();
//
//           await _showSuccessDialog(
//             addJson['msg']?.toString() ?? 'Deposit successful and updated.',
//           );
//         } else {
//           await _showFailureDialog(
//             addJson['msg']?.toString() ?? 'Failed to add deposit fund.',
//           );
//         }
//       } else {
//         final code = createJson['_statusCode'];
//         await _showFailureDialog(
//           createJson['msg']?.toString() ??
//               'Failed to create fund request (HTTP $code).',
//         );
//       }
//     } catch (e) {
//       await _showFailureDialog(
//         "Failed to complete payment process: ${e.toString()}",
//       );
//     } finally {
//       if (mounted) {
//         setState(() {
//           _isProcessingPayment = false;
//           _currentPaymentMethodType = '';
//         });
//       }
//     }
//   }
//
//   Future<void> _softPollBalance({int times = 3}) async {
//     for (var i = 0; i < times; i++) {
//       await Future.delayed(const Duration(seconds: 2));
//       await userController.fetchAndUpdateUserDetails();
//     }
//   }
//
//   // ---------- UI ----------
//   @override
//   Widget build(BuildContext context) {
//     const Color brandRed = Color(0xFFE74C3C);
//     const Color surface = Color(0xFFF9F9FB);
//     const Color orange = Color(0xFFFF9800);
//
//     return Scaffold(
//       backgroundColor: surface,
//       appBar: AppBar(
//         backgroundColor: surface,
//         elevation: 0,
//         leading: Padding(
//           padding: const EdgeInsets.only(left: 12),
//           child: InkWell(
//             onTap: () => Navigator.pop(context),
//             borderRadius: BorderRadius.circular(24),
//             child: Container(
//               width: 36,
//               height: 36,
//               decoration: const BoxDecoration(
//                 color: brandRed,
//                 shape: BoxShape.circle,
//               ),
//               child: const Icon(
//                 Icons.arrow_back_ios_new_rounded,
//                 size: 18,
//                 color: Colors.white,
//               ),
//             ),
//           ),
//         ),
//         title: const Text(
//           'Add Fund',
//           style: TextStyle(
//             color: Colors.black87,
//             fontSize: 18,
//             fontWeight: FontWeight.w800,
//           ),
//         ),
//         centerTitle: false,
//       ),
//       body: SafeArea(
//         child: Stack(
//           children: [
//             GestureDetector(
//               onTap: () => FocusScope.of(context).unfocus(),
//               child: SingleChildScrollView(
//                 padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.stretch,
//                   children: [
//                     const SizedBox(height: 20),
//                     // balance
//                     _BalanceCard(
//                       orange: orange,
//                       userController: userController,
//                     ),
//                     const SizedBox(height: 16),
//
//                     // Amount
//                     Text(
//                       "Enter Amount",
//                       style: GoogleFonts.poppins(
//                         fontSize: 14,
//                         color: Colors.grey.shade700,
//                         fontWeight: FontWeight.w600,
//                       ),
//                     ),
//                     const SizedBox(height: 8),
//                     _AmountPill(controller: amountController, orange: orange),
//                     const SizedBox(height: 8),
//
//                     // quick chips
//                     _QuickChipsRow(
//                       values: const [200, 500, 1000, 2000],
//                       onPick: (v) => amountController.text = v.toString(),
//                     ),
//
//                     const SizedBox(height: 18),
//
//                     // upi apps strip
//                     if (_apps.isNotEmpty)
//                       _AppsStrip(apps: _apps, onTap: _onAppTap),
//
//                     const SizedBox(height: 12),
//
//                     // buttons
//                     _WideBtn(
//                       text: "ADD POINT - UPI",
//                       onPressed: _isProcessingPayment
//                           ? null
//                           : _validateAndPreparePayment,
//                       color: brandRed,
//                       filled: true,
//                     ),
//
//                     const SizedBox(height: 20),
//                     Text(
//                       "Note: Minimum deposit ₹${userController.minDeposit.value.isEmpty ? '1' : userController.minDeposit.value}. Use only your own UPI for quick auto-credit.",
//                       style: GoogleFonts.poppins(
//                         fontSize: 12.5,
//                         color: Colors.grey.shade600,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//
//             // overlay loader
//             if (_isProcessingPayment)
//               Positioned.fill(
//                 child: AbsorbPointer(
//                   absorbing: true,
//                   child: Container(
//                     color: Colors.black.withOpacity(.15),
//                     child: const Center(
//                       child: CircularProgressIndicator(color: Colors.red),
//                     ),
//                   ),
//                 ),
//               ),
//           ],
//         ),
//       ),
//     );
//   }
// }
//
// // ---------- Small UI widgets ----------
//
// class _BalanceCard extends StatelessWidget {
//   final Color orange;
//   final UserController userController;
//   const _BalanceCard({required this.orange, required this.userController});
//
//   @override
//   Widget build(BuildContext context) {
//     return Card(
//       elevation: 2.5,
//       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
//       child: Column(
//         children: [
//           const SizedBox(height: 30),
//           Container(
//             height: 48,
//             width: double.infinity,
//             decoration: const BoxDecoration(color: Colors.black),
//             alignment: Alignment.center,
//             child: Text(
//               "MatkaFun",
//               style: GoogleFonts.poppins(fontSize: 16, color: Colors.white),
//             ),
//           ),
//           Padding(
//             padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
//             child: Row(
//               children: [
//                 const CircleAvatar(
//                   radius: 28,
//                   backgroundColor: Colors.white,
//                   child: Icon(
//                     Icons.account_balance_wallet_rounded,
//                     size: 28,
//                     color: Color(0xFFE74C3C),
//                   ),
//                 ),
//                 const SizedBox(width: 14),
//                 Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Obx(
//                       () => Text(
//                         "₹ ${userController.walletBalance.value}",
//                         style: GoogleFonts.poppins(
//                           fontSize: 26,
//                           fontWeight: FontWeight.w700,
//                         ),
//                       ),
//                     ),
//                     const SizedBox(height: 6),
//                     Text(
//                       "Current Balance",
//                       style: GoogleFonts.poppins(
//                         fontSize: 13.5,
//                         color: Colors.black54,
//                       ),
//                     ),
//                   ],
//                 ),
//                 const Spacer(),
//                 Row(
//                   children: [
//                     Container(
//                       width: 28,
//                       height: 28,
//                       decoration: BoxDecoration(
//                         color: Colors.redAccent,
//                         borderRadius: BorderRadius.circular(14),
//                       ),
//                     ),
//                     Transform.translate(
//                       offset: const Offset(-10, 0),
//                       child: Container(
//                         width: 28,
//                         height: 28,
//                         decoration: BoxDecoration(
//                           color: orange,
//                           borderRadius: BorderRadius.circular(14),
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _AmountPill extends StatelessWidget {
//   final TextEditingController controller;
//   final Color orange;
//   const _AmountPill({required this.controller, required this.orange});
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(40),
//         boxShadow: [
//           BoxShadow(
//             blurRadius: 10,
//             color: Colors.black.withOpacity(0.05),
//             offset: const Offset(0, 4),
//           ),
//         ],
//       ),
//       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
//       child: Row(
//         children: [
//           CircleAvatar(
//             radius: 22,
//             backgroundColor: Colors.red,
//             child: const Icon(Icons.currency_rupee, color: Colors.white),
//           ),
//           const SizedBox(width: 10),
//           Expanded(
//             child: TextField(
//               controller: controller,
//               cursorColor: orange,
//               keyboardType: TextInputType.number,
//               inputFormatters: [FilteringTextInputFormatter.digitsOnly],
//               decoration: InputDecoration(
//                 hintText: 'Enter Amount',
//                 hintStyle: GoogleFonts.poppins(color: Colors.grey),
//                 border: InputBorder.none,
//               ),
//               style: GoogleFonts.poppins(fontSize: 16),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _QuickChipsRow extends StatelessWidget {
//   final List<int> values;
//   final void Function(int value) onPick;
//   const _QuickChipsRow({required this.values, required this.onPick});
//
//   @override
//   Widget build(BuildContext context) {
//     return Wrap(
//       spacing: 8,
//       children: values
//           .map(
//             (v) => ActionChip(
//               label: Text(
//                 '₹$v',
//                 style: const TextStyle(
//                   fontWeight: FontWeight.w700,
//                   color: Colors.black87,
//                 ),
//               ),
//               onPressed: () => onPick(v),
//               backgroundColor: Colors.white,
//               side: const BorderSide(color: Color(0xFFE0E0E0)),
//               elevation: 0,
//             ),
//           )
//           .toList(),
//     );
//   }
// }
//
// class _AppsStrip extends StatelessWidget {
//   final List<UpiApp> apps;
//   final void Function(UpiApp) onTap;
//   const _AppsStrip({required this.apps, required this.onTap});
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.symmetric(vertical: 8),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           const Text(
//             'Available UPI Apps',
//             style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
//           ),
//           const SizedBox(height: 8),
//           SizedBox(
//             height: 64,
//             child: ListView.separated(
//               scrollDirection: Axis.horizontal,
//               itemCount: apps.length,
//               separatorBuilder: (_, __) => const SizedBox(width: 12),
//               itemBuilder: (_, i) {
//                 final a = apps[i];
//                 return InkWell(
//                   onTap: () => onTap(a), // ✅ parent validates + launches
//                   borderRadius: BorderRadius.circular(32),
//                   child: Column(
//                     children: [
//                       CircleAvatar(
//                         radius: 22,
//                         backgroundColor: const Color(0xFFF1F1F1),
//                         child: SizedBox(
//                           height: 28,
//                           width: 28,
//                           child: a.icon != null
//                               ? Image.memory(a.icon!)
//                               : const Icon(Icons.payment),
//                         ),
//                       ),
//                       const SizedBox(height: 4),
//                       SizedBox(
//                         width: 70,
//                         child: Text(
//                           a.name ?? 'UPI',
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                           textAlign: TextAlign.center,
//                           style: const TextStyle(fontSize: 11),
//                         ),
//                       ),
//                     ],
//                   ),
//                 );
//               },
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _WideBtn extends StatelessWidget {
//   final String text;
//   final VoidCallback? onPressed;
//   final Color color;
//   final bool filled;
//   const _WideBtn({
//     required this.text,
//     required this.onPressed,
//     required this.color,
//     required this.filled,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return SizedBox(
//       height: 54,
//       child: ElevatedButton(
//         onPressed: onPressed,
//         style: filled
//             ? ElevatedButton.styleFrom(
//                 elevation: 0,
//                 backgroundColor: color,
//                 foregroundColor: Colors.white,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//               )
//             : ElevatedButton.styleFrom(
//                 elevation: 0,
//                 backgroundColor: Colors.white,
//                 foregroundColor: color,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 side: BorderSide(color: color, width: 1.4),
//               ),
//         child: Text(
//           text,
//           style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
//         ),
//       ),
//     );
//   }
// }
