import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import '../Helper/TranslationHelper.dart';
import '../Helper/UserController.dart';
import '../ulits/Constents.dart';

class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key});

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

// Methods
class WithdrawalMethod {
  static const String googlePay = "Google Pay";
  static const String phonePe = "PhonePe";
  static const String paytm = "Paytm";
  static const String bankAccount = "Bank Account";
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  // --- State ---
  int currentBalance = 0;

  final TextEditingController amountController = TextEditingController();
  final TextEditingController paymentNumberController = TextEditingController();
  final TextEditingController bankNameController = TextEditingController();
  final TextEditingController holderNameController = TextEditingController();
  final TextEditingController accountNumberController = TextEditingController();
  final TextEditingController ifscCodeController = TextEditingController();

  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  String selectedMethod = WithdrawalMethod.googlePay;
  String currentLangCode = GetStorage().read("language")?.toString() ?? "en";
  late final int minimumWithdrawalAmount;
  final Map<String, String> _translationCache = {};

  final String _apiBaseUrl = Constant.apiEndpoint;

  // THEME
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color brandRed = Color(0xFFE74C3C);
  static const Color _softGrey = Color(0xFF8B8F97);
  static const Color _chipBg = Color(0xFFFFFFFF);

  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    minimumWithdrawalAmount = _readMinWithdrawalFromStorage();
    _loadCurrentBalance();

    // refresh open/closed banner + button enabled state
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    amountController.dispose();
    paymentNumberController.dispose();
    bankNameController.dispose();
    holderNameController.dispose();
    accountNumberController.dispose();
    ifscCodeController.dispose();
    super.dispose();
  }

  /* ------------- Helpers ------------- */

  int _readMinWithdrawalFromStorage() {
    final v = GetStorage().read("minimumWithdrawalAmount");
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) {
      final p = int.tryParse(v) ?? double.tryParse(v)?.toInt();
      if (p != null) return p;
    }
    return 1000;
  }

  void _loadCurrentBalance({bool refreshUI = false}) {
    final raw = userController.walletBalance.value;
    double asDouble;
    if (raw is num) {
      asDouble = (raw as num).toDouble();
    } else if (raw is String) {
      asDouble = double.tryParse(raw) ?? 0.0;
    } else {
      asDouble = 0.0;
    }
    final next = asDouble.floor();
    if (refreshUI && mounted) {
      setState(() => currentBalance = next);
    } else {
      currentBalance = next;
    }
  }

  Future<String> _t(String text) async {
    if (_translationCache.containsKey(text)) return _translationCache[text]!;
    final tr = await TranslationHelper.translate(text, currentLangCode);
    _translationCache[text] = tr;
    return tr;
  }

  // --- Time helpers (same-day window only) ---
  int? _parseTimeToMinutes(dynamic raw) {
    if (raw == null) return null;
    String s = raw.toString().trim();
    if (s.isEmpty) return null;
    String t = s.toLowerCase();
    final bool isAM = t.endsWith('am');
    final bool isPM = t.endsWith('pm');
    if (isAM || isPM) {
      t = t.replaceAll(RegExp(r'\s*am$|\s*pm$'), '');
    }
    final parts = t.split(':');
    if (parts.length < 2) return null;

    int hour = int.tryParse(parts[0]) ?? 0;
    int minute = int.tryParse(parts[1]) ?? 0;

    if (isPM && hour < 12) hour += 12;
    if (isAM && hour == 12) hour = 0;

    hour = hour.clamp(0, 23);
    minute = minute.clamp(0, 59);
    return hour * 60 + minute;
  }

  bool _isWithinWindow(int nowMin, int startMin, int endMin) {
    if (startMin >= endMin) return false;
    return nowMin >= startMin && nowMin <= endMin;
  }

  String _asHHmm(dynamic raw) {
    final m = _parseTimeToMinutes(raw);
    if (m == null) return raw?.toString() ?? '';

    int hour = m ~/ 60;
    int minute = m % 60;

    String period = hour >= 12 ? "PM" : "AM";
    int displayHour = hour % 12;
    if (displayHour == 0) displayHour = 12;

    final h = displayHour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');
    return '$h:$mm $period';
  }


  InputDecoration _pillInputDecoration(String hintText, {IconData? icon}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.poppins(color: Colors.grey),
      prefixIcon: icon != null ? Icon(icon, color: brandRed) : null,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: brandRed, width: 1.6),
      ),
    );
  }

  Widget _methodTile({
    required String method,
    required String logoPath,
    required String subtitle,
  }) {
    final bool isSelected = selectedMethod == method;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() {
        selectedMethod = method;
        if (method != WithdrawalMethod.bankAccount) {
          bankNameController.clear();
          holderNameController.clear();
          accountNumberController.clear();
          ifscCodeController.clear();
        } else {
          paymentNumberController.clear();
        }
      }),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? brandRed : const Color(0xFFDADFE6),
            width: isSelected ? 1.6 : 1.0,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: const Color(0xFFF3F3F3),
              child: Builder(
                builder: (_) {
                  const fallback = Icon(
                    Icons.payment_outlined,
                    size: 22,
                    color: _softGrey,
                  );
                  return Image.asset(
                    logoPath,
                    width: 26,
                    height: 26,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => fallback,
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FutureBuilder<String>(
                future: _t(method),
                builder: (_, m) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (m.data ?? method),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FutureBuilder<String>(
                      future: _t(subtitle),
                      builder: (_, s) => Text(
                        s.data ?? subtitle,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _softGrey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? brandRed : Colors.black26,
                  width: 1.4,
                ),
                color: isSelected ? brandRed : Colors.transparent,
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String hint, {
    TextInputType keyboardType = TextInputType.text,
    IconData? icon,
  }) {
    return FutureBuilder<String>(
      future: _t(hint),
      builder: (context, snap) {
        return TextField(
          controller: controller,
          keyboardType: keyboardType,
          cursorColor: brandRed,
          decoration: _pillInputDecoration(snap.data ?? hint, icon: icon),
          style: GoogleFonts.poppins(fontSize: 15.5),
        );
      },
    );
  }

  Widget _bankFields() {
    return Column(
      children: [
        _textField(
          bankNameController,
          "Bank Name",
          icon: Icons.account_balance,
        ),
        const SizedBox(height: 12),
        _textField(
          holderNameController,
          "Account Holder Name",
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 12),
        _textField(
          accountNumberController,
          "Account Number",
          keyboardType: TextInputType.number,
          icon: Icons.numbers,
        ),
        const SizedBox(height: 12),
        _textField(ifscCodeController, "IFSC Code", icon: Icons.tag),
      ],
    );
  }

  Widget _dynamicFields() {
    String hint;
    IconData leading = Icons.account_balance_wallet_outlined;
    switch (selectedMethod) {
      case WithdrawalMethod.googlePay:
        hint = "Enter Google Pay UPI ID";
        leading = Icons.currency_rupee;
        break;
      case WithdrawalMethod.phonePe:
        hint = "Enter PhonePe UPI ID";
        leading = Icons.currency_rupee;
        break;
      case WithdrawalMethod.paytm:
        hint = "Enter Paytm Number";
        leading = Icons.call;
        break;
      default:
        hint = "Enter UPI ID/Number";
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _textField(
          amountController,
          "Enter Amount",
          keyboardType: TextInputType.number,
          icon: Icons.currency_rupee,
        ),
        const SizedBox(height: 10),
        if (selectedMethod != WithdrawalMethod.bankAccount)
          _textField(
            paymentNumberController,
            hint,
            keyboardType: selectedMethod == WithdrawalMethod.paytm
                ? TextInputType.phone
                : TextInputType.text,
            icon: leading,
          )
        else
          _bankFields(),
      ],
    );
  }

  List<int> _suggestedAmounts() {
    final base = minimumWithdrawalAmount;
    final set = {base, base * 2, base * 3, 5000}..removeWhere((e) => e <= 0);
    final list = set.toList()..sort();
    return list;
  }

  Widget _amountChips() {
    final items = _suggestedAmounts();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items
          .map(
            (v) => ActionChip(
              backgroundColor: _chipBg,
              side: const BorderSide(color: Color(0xFFE0E0E0)),
              label: Text(
                '₹$v',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
              onPressed: () => setState(() => amountController.text = '$v'),
            ),
          )
          .toList(),
    );
  }

  /* ------------- API ------------- */

  Future<void> _performWithdrawal() async {
    FocusScope.of(context).unfocus();

    // 🗓️ Sunday block
    final now = DateTime.now();
    if (now.weekday == DateTime.sunday) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(await _t("Withdrawals are not allowed on Sundays.")),
        ),
      );
      return;
    }

    // 🕒 Time-window guard
    final String openStr = userController.withdrawOpenTime.toString();
    final String closeStr = userController.withdrawCloseTime.toString();
    final int nowMin = now.hour * 60 + now.minute;
    final int? startMin = _parseTimeToMinutes(openStr);
    final int? endMin = _parseTimeToMinutes(closeStr);
    if (startMin == null || endMin == null || startMin >= endMin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            await _t("Withdrawal window is not configured correctly."),
          ),
        ),
      );
      return;
    }
    if (!_isWithinWindow(nowMin, startMin, endMin)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            await _t(
              "Withdrawals are allowed only between ${_asHHmm(openStr)} and ${_asHHmm(closeStr)}.",
            ),
          ),
        ),
      );
      return;
    }

    // --- Existing validations ---
    final amountText = amountController.text.trim();
    final paymentDetail = paymentNumberController.text.trim();
    final String? accessToken = GetStorage().read('accessToken')?.toString();
    final String registerId = GetStorage().read('registerId')?.toString() ?? '';

    if (accessToken == null || accessToken.isEmpty || registerId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(await _t("Please log in again to continue."))),
      );
      return;
    }

    if (amountText.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(await _t("Please enter an amount."))),
      );
      return;
    }
    final int? amount = int.tryParse(amountText);
    if (amount == null || amount <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(await _t("Please enter a valid amount."))),
      );
      return;
    }

    if (amount < minimumWithdrawalAmount) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            await _t("Minimum withdrawal amount is ₹$minimumWithdrawalAmount."),
          ),
        ),
      );
      return;
    }

    if (amount > currentBalance) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(await _t("Insufficient balance."))),
      );
      return;
    }

    String withdrawType;
    Map<String, dynamic> requestBody = {
      "registerId": registerId,
      "amount": amount,
    };

    switch (selectedMethod) {
      case WithdrawalMethod.googlePay:
        withdrawType = "googlePay";
        if (paymentDetail.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(await _t("Please enter Google Pay UPI ID.")),
            ),
          );
          return;
        }
        requestBody["upiId"] = paymentDetail;
        break;
      case WithdrawalMethod.phonePe:
        withdrawType = "phonePe";
        if (paymentDetail.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(await _t("Please enter PhonePe UPI ID."))),
          );
          return;
        }
        requestBody["upiId"] = paymentDetail;
        break;
      case WithdrawalMethod.paytm:
        withdrawType = "paytm";
        if (paymentDetail.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(await _t("Please enter Paytm Number."))),
          );
          return;
        }
        requestBody["upiId"] = paymentDetail;
        break;
      case WithdrawalMethod.bankAccount:
        withdrawType = "bank";
        if (bankNameController.text.trim().isEmpty ||
            holderNameController.text.trim().isEmpty ||
            accountNumberController.text.trim().isEmpty ||
            ifscCodeController.text.trim().isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(await _t("Please fill all bank details."))),
          );
          return;
        }
        requestBody["bankName"] = bankNameController.text.trim();
        requestBody["accountHolderName"] = holderNameController.text.trim();
        requestBody["accountNumber"] = accountNumberController.text.trim();
        requestBody["ifscCode"] = ifscCodeController.text.trim();
        break;
      default:
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(await _t("Please select a withdrawal method.")),
          ),
        );
        return;
    }

    requestBody["withdrawType"] = withdrawType;

    log("Withdraw Request Body: ${json.encode(requestBody)}");

    try {
      final response = await http.post(
        Uri.parse('${_apiBaseUrl}withdraw-fund-request'),
        headers: {
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: json.encode(requestBody),
      );

      log("Withdraw Response Status: ${response.statusCode}");
      log("Withdraw Response Body: ${response.body}");

      if (!mounted) return;

      if (response.statusCode == 200) {
        final responseBody = json.decode(response.body);
        if (responseBody['status'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                await _t("Withdrawal request submitted successfully!"),
              ),
            ),
          );
          _clearFields();
          _loadCurrentBalance(refreshUI: true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                responseBody['msg'] ?? await _t("Withdrawal request failed."),
              ),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(await _t("Server error: ${response.statusCode}")),
          ),
        );
      }
    } catch (e) {
      log("Error during withdrawal request: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(await _t("An error occurred: $e"))),
      );
    }
  }

  void _clearFields() {
    amountController.clear();
    paymentNumberController.clear();
    bankNameController.clear();
    holderNameController.clear();
    accountNumberController.clear();
    ifscCodeController.clear();
  }

  /* ------------- UI ------------- */

  @override
  Widget build(BuildContext context) {
    const Color orange = Color(0xFFFF9800);

    final now = DateTime.now();
    final bool isSunday = now.weekday == DateTime.sunday;

    final String openStr = userController.withdrawOpenTime.toString();
    final String closeStr = userController.withdrawCloseTime.toString();

    final int? startMin = _parseTimeToMinutes(openStr);
    final int? endMin = _parseTimeToMinutes(closeStr);
    final int nowMin = now.hour * 60 + now.minute;

    final bool validWindow =
        (startMin != null && endMin != null && startMin < endMin);
    final bool insideWindow = validWindow
        ? _isWithinWindow(nowMin, startMin!, endMin!)
        : false;

    final bool canSubmit = (!isSunday) && validWindow && insideWindow;

    String statusText;
    Color statusBg;
    Color statusBorder;
    IconData statusIcon;

    if (isSunday) {
      statusText = "Withdrawals are closed on Sundays.";
      statusBg = const Color(0xFFFFE5E5);
      statusBorder = const Color(0xFFFFC2C2);
      statusIcon = Icons.block;
    } else if (!validWindow) {
      statusText = "Withdrawal window is not configured correctly.";
      statusBg = const Color(0xFFFFF4DE);
      statusBorder = const Color(0xFFFFE0A3);
      statusIcon = Icons.warning_amber_rounded;
    } else if (!insideWindow) {
      statusText =
          "Closed now • Available ${_asHHmm(openStr)}–${_asHHmm(closeStr)}";
      statusBg = const Color(0xFFFFF4DE);
      statusBorder = const Color(0xFFFFE0A3);
      statusIcon = Icons.schedule;
    } else {
      statusText = "Open now • ${_asHHmm(openStr)}–${_asHHmm(closeStr)}";
      statusBg = const Color(0xFFE7F0FF);
      statusBorder = const Color(0xFFC7DAFF);
      statusIcon = Icons.check_circle_outline;
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        leadingWidth: 52,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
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
        title: FutureBuilder<String>(
          future: _t("Withdraw Funds"),
          builder: (_, s) => Text(
            s.data ?? "Withdraw Funds",
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              // Status banner
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusBorder),
                ),
                child: Row(
                  children: [
                    Icon(statusIcon, color: Colors.black87),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        statusText,
                        style: GoogleFonts.poppins(
                          color: Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              _BalanceCard(orange: orange, userController: userController),

              const SizedBox(height: 14),

              // Min & Help note
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFECECEC)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: brandRed),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Minimum withdrawal ₹$minimumWithdrawalAmount",
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Quick amount chips
              _amountChips(),
              const SizedBox(height: 8),

              // Methods
              _methodTile(
                method: WithdrawalMethod.googlePay,
                logoPath: 'assets/images/gpay_deposit.png',
                subtitle: "Manual approve by Admin",
              ),
              _methodTile(
                method: WithdrawalMethod.phonePe,
                logoPath: "assets/images/phonepe_deposit.png",
                subtitle: "Manual approve by Admin",
              ),
              _methodTile(
                method: WithdrawalMethod.paytm,
                logoPath: "assets/images/paytm_deposit.png",
                subtitle: "Manual approve by Admin",
              ),
              _methodTile(
                method: WithdrawalMethod.bankAccount,
                logoPath: "assets/images/bank_emoji.png",
                subtitle: "Manual approve by Admin",
              ),

              const SizedBox(height: 8),

              // Fields
              _dynamicFields(),

              const SizedBox(height: 16),

              // Submit
              FutureBuilder<String>(
                future: _t("SUBMIT"),
                builder: (_, snap) {
                  return SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: canSubmit ? _performWithdrawal : null,
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: brandRed,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.black26,
                        disabledForegroundColor: Colors.white70,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: .3,
                        ),
                      ),
                      child: Text(snap.data ?? "SUBMIT"),
                    ),
                  );
                },
              ),

              const SizedBox(height: 14),

              // Help card
              FutureBuilder<String>(
                future: _t("For withdraw related queries call\nor WhatsApp"),
                builder: (context, s1) {
                  final openStrLocal = _asHHmm(openStr);
                  final closeStrLocal = _asHHmm(closeStr);
                  return FutureBuilder<String>(
                    future: _t(
                      "Monday to Saturday • $openStrLocal to $closeStrLocal.",
                    ),
                    builder: (context, s2) {
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFECECEC)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              s1.data ??
                                  "For withdraw related queries call\nor WhatsApp",
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s2.data ??
                                  "Monday to Saturday • $openStrLocal to $closeStrLocal.",
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.black87,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* --------- Small UI Widgets --------- */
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
              "Tara567",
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
                    color: Colors.blueAccent,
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
