import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import '../../../../ulits/ColorsR.dart';
import '../../../Components/showAccountRecoveryDialog.dart';
import '../../../Helper/Toast.dart';
import '../SetMPIN/SetNewPinScreen.dart';
import '../ulits/Constents.dart';
import 'CreateAccountScreen.dart';

class EnterMobileScreen extends StatefulWidget {
  const EnterMobileScreen({super.key});

  @override
  State<EnterMobileScreen> createState() => _EnterMobileScreenState();
}

class _EnterMobileScreenState extends State<EnterMobileScreen> {
  final TextEditingController mobileController = TextEditingController();
  final storage = GetStorage();

  bool isLoading = false;

  // ---- Validation (unchanged) ----
  String? validateMobile(String mobile) {
    if (mobile.isEmpty) return 'Mobile number is required';
    if (!RegExp(r'^[0-9]{10}$').hasMatch(mobile)) {
      return 'Enter a valid 10-digit mobile number';
    }
    return null;
  }

  // ---- API call (unchanged) ----
  Future<void> _handleNextPressed() async {
    final mobile = mobileController.text.trim();
    final validation = validateMobile(mobile);

    if (validation != null) {
      popToast(validation, 4, Colors.white, ColorsR.appColorRed);
      return;
    }

    setState(() => isLoading = true);

    try {
      final response = await http
          .post(
            Uri.parse('${Constant.apiEndpoint}check-mobile'),
            headers: {
              'deviceId': 'qwert',
              'deviceName': 'sm2233',
              'accessStatus': '1',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({"mobileNo": int.tryParse(mobile)}),
          )
          .timeout(const Duration(seconds: 10));

      final statusCode = response.statusCode;

      if (statusCode == 200) {
        final data = jsonDecode(response.body);
        final statusRaw = data['status'];
        final bool status = statusRaw.toString().toLowerCase() == "true";

        storage.write('mobile', mobile);

        if (status) {
          // account exists → Direct navigate to SetNewPinScreen
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SetNewPinScreen(mobile: mobile),
            ),
          );
        } else {
          // create account
          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
          );
        }
      } else {
        popToast(
          "Server Error: $statusCode",
          4,
          Colors.white,
          ColorsR.appColorRed,
        );
      }
    } on TimeoutException {
      popToast(
        "Request timed out. Please check your internet connection.",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
    } catch (e) {
      popToast(
        "Something went wrong. Please try again.",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  void dispose() {
    mobileController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Brand colors (permission screen ke saath match)
    final Color brandRed = ColorsR.appColorRed ?? const Color(0xFFD24A45);
    final Color softGrey = const Color(0xFF8B8F97);

    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FB),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 50),

              // ----- Title + right icon -----
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ENTER NUMBER',
                          style: GoogleFonts.poppins(
                            color: brandRed,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Enter your valid mobile number',
                          style: GoogleFonts.poppins(
                            color: softGrey,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.smartphone_outlined,
                    color: brandRed.withOpacity(.95),
                    size: 44,
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // ----- Pill text field with shadow -----
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: TextField(
                  controller: mobileController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  maxLength: 10,
                  cursorColor: brandRed,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  onChanged: (value) {
                    // If autofill gives +91XXXXXXXXXX → keep last 10
                    final digitsOnly = value.replaceAll(RegExp(r'\D'), '');
                    if (digitsOnly.length > 10) {
                      final last10 = digitsOnly.substring(
                        digitsOnly.length - 10,
                      );
                      mobileController.text = last10;
                      mobileController.selection = TextSelection.fromPosition(
                        TextPosition(offset: last10.length),
                      );
                    }
                  },
                  decoration: InputDecoration(
                    counterText: "",
                    hintText: 'Enter mobile number',
                    hintStyle: GoogleFonts.poppins(
                      color: softGrey.withOpacity(.9),
                      fontSize: 15,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
                    ),
                    border: InputBorder.none,
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 12.0),
                      child: Icon(
                        Icons.phone_iphone_rounded,
                        color: softGrey.withOpacity(.9),
                      ),
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                  ),
                  onSubmitted: (_) => _handleNextPressed(),
                ),
              ),

              // push CTA to bottom like screenshot
              const Spacer(),
            ],
          ),
        ),
      ),

      // ----- Bottom rounded CTA with shadow -----
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 22,
            right: 22,
            bottom: 18 + MediaQuery.of(context).viewInsets.bottom * 0.0,
            top: 6,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 12,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: SizedBox(
                height: 56,
                child: ElevatedButton(
                  onPressed: isLoading ? null : _handleNextPressed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brandRed,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    textStyle: GoogleFonts.poppins(
                      fontSize: 16,
                      letterSpacing: 1.0,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : const Text('NEXT'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
