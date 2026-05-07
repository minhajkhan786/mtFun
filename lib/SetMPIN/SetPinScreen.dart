import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/Login/CreateAccountScreen.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../ulits/ColorsR.dart';
import '../../Helper/Toast.dart';
import '../login/VerifyMobileScreen.dart';
import '../ulits/Constents.dart';

class SetPinScreen extends StatefulWidget {
  const SetPinScreen({super.key});

  @override
  State<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<SetPinScreen> {
  final storage = GetStorage();
  bool isLoading = false;

  // Controllers & focus nodes for 4+4 cells
  final _eControllers = List.generate(
    4,
    (_) => TextEditingController(),
    growable: false,
  );
  final _cControllers = List.generate(
    4,
    (_) => TextEditingController(),
    growable: false,
  );
  final _eFocus = List.generate(4, (_) => FocusNode(), growable: false);
  final _cFocus = List.generate(4, (_) => FocusNode(), growable: false);

  String get _pin => _eControllers.map((c) => c.text).join();
  String get _confirmPin => _cControllers.map((c) => c.text).join();

  @override
  void dispose() {
    for (final c in _eControllers) c.dispose();
    for (final c in _cControllers) c.dispose();
    for (final f in _eFocus) f.dispose();
    for (final f in _cFocus) f.dispose();
    super.dispose();
  }

  // ----- Updated flow for password-based registration -----
  Future<void> _onGeneratePin() async {
    final pin = _pin;
    final cpin = _confirmPin;

    if (pin.length != 4 || !RegExp(r'^\d{4}$').hasMatch(pin)) {
      popToast(
        "Please enter a valid 4-digit MPIN",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
      return;
    }
    if (cpin.length != 4) {
      popToast(
        "Please confirm your 4-digit MPIN",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
      return;
    }
    if (pin != cpin) {
      popToast(
        "MPIN & Confirm MPIN do not match",
        4,
        Colors.white,
        ColorsR.appColorRed,
      );
      return;
    }

    final mobile = storage.read('mobile');
    if (mobile == null || mobile.toString().isEmpty) {
      popToast("Mobile number not found", 4, Colors.white, ColorsR.appColorRed);
      return;
    }

    // Save the MPIN and proceed to registration (no OTP needed)
    storage.write('user_mpin', pin);
    popToast("MPIN set successfully", 2, Colors.white, Colors.green);
    
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const VerifyMobileScreen()),
    );
  }

  // ---- UI helpers ----
  final Color _brandRed = const Color(0xFFD24A45);
  final Color _softGrey = const Color(0xFF8B8F97);

  Widget _pinPill({
    required List<TextEditingController> ctrls,
    required List<FocusNode> foci,
  }) {
    // rounded white card with shadow, with 4 underlined cells inside
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
      child: Row(
        children: List.generate(4, (i) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: i == 0 ? 6 : 8,
                right: i == 3 ? 6 : 8,
              ),
              child: TextField(
                controller: ctrls[i],
                focusNode: foci[i],
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: _softGrey,
                  letterSpacing: 2,
                ),
                obscureText: true,
                obscuringCharacter: '•',
                maxLength: 1,
                cursorColor: _brandRed,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(1),
                ],
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  contentPadding: const EdgeInsets.only(bottom: 10),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: Color(0xFFBFC5CE),
                      width: 1.2,
                    ),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: _brandRed, width: 1.4),
                  ),
                ),
                onChanged: (v) {
                  if (v.length == 1 && i < 3) {
                    foci[i + 1].requestFocus();
                  }
                  if (v.isEmpty && i > 0) {
                    foci[i - 1].requestFocus();
                  }
                },
              ),
            ),
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FB),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: ListView(
            children: [
              const SizedBox(height: 18),

              // top-right back
              Row(
                children: [
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: _brandRed,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CreateAccountScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'BACK',
                    style: TextStyle(
                      color: _brandRed,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MPIN',
                          style: GoogleFonts.poppins(
                            color: _brandRed,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Create MPIN for login',
                          style: GoogleFonts.poppins(
                            color: _softGrey,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.lock_outline_rounded,
                    color: _brandRed.withOpacity(.95),
                    size: 44,
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Enter MPIN
              Text(
                'Enter MPIN',
                style: GoogleFonts.poppins(
                  color: const Color(0xFF3C3F44),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              _pinPill(ctrls: _eControllers, foci: _eFocus),

              const SizedBox(height: 22),

              // Confirm MPIN
              Text(
                'Confirm MPIN',
                style: GoogleFonts.poppins(
                  color: const Color(0xFF3C3F44),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              _pinPill(ctrls: _cControllers, foci: _cFocus),

              const SizedBox(height: 80),

              // Button (rounded red with shadow)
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
                child: SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : _onGeneratePin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandRed,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(32),
                      ),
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
                        : const Text('GENERATE MPIN'),
                  ),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}