import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import '../Helper/Toast.dart';
import '../HomeScreen/HomeScreen.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';

class SetNewPinScreen extends StatefulWidget {
  final String mobile;
  const SetNewPinScreen({super.key, required this.mobile});

  @override
  State<SetNewPinScreen> createState() => _SetNewPinScreenState();
}

class _SetNewPinScreenState extends State<SetNewPinScreen> {
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController pinController = TextEditingController();
  final storage = GetStorage();

  late final String fcmToken;

  bool isLoading = false;

  // THEME shortcuts (aligned to app-wide theme you're using)
  Color get brandRed => ColorsR.appColorRed; // primary brand action
  final Color softGrey = const Color(0xFF8B8F97);
  final Color bg = const Color(0xFFF9F9FB);

  @override
  void initState() {
    super.initState();
    fcmToken = storage.read('fcmToken') ?? '';
    log("FCM Token: $fcmToken");
  }

  @override
  void dispose() {
    passwordController.dispose();
    pinController.dispose();
    super.dispose();
  }

  Future<void> setNewPin() async {
    final password = passwordController.text.trim();
    final newPin = pinController.text.trim();

    if (password.isEmpty) {
      popToast(
        "Please enter your password",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
      return;
    }
    if (newPin.length != 4 || !RegExp(r'^\d{4}$').hasMatch(newPin)) {
      popToast(
        "Please enter a 4-digit PIN",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
      return;
    }

    setState(() => isLoading = true);

    final body = {
      "mobileNo": widget.mobile,
      "password": password,
      "security_pin": newPin,
      "fcmToken": fcmToken,
    };

    try {
      final response = await http.post(
        Uri.parse('${Constant.apiEndpoint}reset-mpin'),
        headers: const {
          'Content-Type': 'application/json',
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
        },
        body: jsonEncode(body),
      );

      log("📤 Request Body: $body");
      log("📥 Response: ${response.body}");

      final json = jsonDecode(response.body);
      final msg = json['msg'] ?? "Something went wrong";
      final status = json['status'] == true;

      if (status) {
        final info = json['info'] as Map<String, dynamic>? ?? {};

        // Try to find in info, fallback to root, ensure String
        String? regId = info['registerId']?.toString();
        if (regId == null && json.containsKey('registerId')) {
          regId = json['registerId']?.toString();
        }

        String? token = info['accessToken']?.toString();
        if (token == null && json.containsKey('accessToken')) {
          token = json['accessToken']?.toString();
        }

        log("💾 Saving token: $token");
        log("💾 Saving registerId: $regId");

        // Save to storage
        storage.write('user_mpin', newPin);

        if (regId != null && regId.isNotEmpty) {
          storage.write('registerId', regId);
        } else {
          log("⚠️ registerId not found in response!");
        }

        if (token != null && token.isNotEmpty) {
          storage.write('accessToken', token);
        } else {
          log("⚠️ accessToken not found in response!");
        }

        popToast(msg, 2, Colors.white, Colors.green);

        if (!mounted) return;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        popToast(msg, 4, Colors.white, ColorsR.appColorRed);
      }
    } catch (e) {
      popToast("❌ Error: $e", 4, Colors.white, ColorsR.appColorRed);
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // ---------- UI HELPERS ----------
  InputDecoration _pillInputDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: GoogleFonts.poppins(
      color: softGrey.withOpacity(.9),
      fontSize: 15,
    ),
    border: InputBorder.none,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
  );

  BoxDecoration _pillBox() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(28),
    boxShadow: const [
      BoxShadow(color: Color(0x1A000000), blurRadius: 14, offset: Offset(0, 6)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 22),

              // Header (brand style)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SET NEW PIN',
                          style: GoogleFonts.poppins(
                            color: brandRed,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Enter password and choose a new MPIN',
                          style: GoogleFonts.poppins(
                            color: softGrey,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.password_rounded,
                    color: brandRed.withOpacity(.95),
                    size: 40,
                  ),
                ],
              ),

              const SizedBox(height: 36),

              // Password Field (pill)
              Text(
                'Enter Password',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: _pillBox(),
                child: TextField(
                  controller: passwordController,
                  obscureText: true,
                  cursorColor: brandRed,
                  decoration: _pillInputDecoration('Your account password'),
                ),
              ),

              const SizedBox(height: 18),

              // New PIN Field (pill)
              Text(
                'Enter New mPIN',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: _pillBox(),
                child: TextField(
                  controller: pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  cursorColor: brandRed,
                  maxLength: 4,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: _pillInputDecoration('4-digit MPIN'),
                ),
              ),

              const SizedBox(height: 26),

              // CTA with shadow (brand style)
              DecoratedBox(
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
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : setNewPin,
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
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.6,
                              ),
                            )
                          : const Text('SET PIN'),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}