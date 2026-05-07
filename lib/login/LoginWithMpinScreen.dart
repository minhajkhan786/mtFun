import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';

import '../Helper/Toast.dart';
import '../HomeScreen/HomeScreen.dart';
import '../SetMPIN/SetNewPinScreen.dart';
import '../ulits/ColorsR.dart';
import '../ulits/Constents.dart';

/// Toggle here when you want to enable/disable biometrics
const bool kBiometricEnabled = false;

class LoginWithMpinScreen extends StatefulWidget {
  const LoginWithMpinScreen({super.key});

  @override
  State<LoginWithMpinScreen> createState() => _LoginWithMpinScreenState();
}

class _LoginWithMpinScreenState extends State<LoginWithMpinScreen> {
  final TextEditingController mpinController = TextEditingController();
  final FocusNode _pinFocus = FocusNode();

  // Will not be used while kBiometricEnabled=false
  final LocalAuthentication auth = LocalAuthentication();
  final GetStorage storage = GetStorage();
  late String mobile;

  @override
  void initState() {
    super.initState();
    // Auto biometric only if enabled
    if (kBiometricEnabled) {
      Future.delayed(Duration.zero, _tryBiometricAuth);
    }
    mobile = storage.read('mobile') ?? '';
  }

  /// Try biometric authentication (guarded by flag)
  Future<void> _tryBiometricAuth() async {
    if (!kBiometricEnabled) return; // hard stop when disabled
    try {
      final isAvailable = await auth.canCheckBiometrics;
      final isDeviceSupported = await auth.isDeviceSupported();
      final biometrics = await auth.getAvailableBiometrics();

      if (!isAvailable || !isDeviceSupported || biometrics.isEmpty) {
        log("Biometric not available or supported");
        return;
      }

      final ok = await auth.authenticate(
        localizedReason: 'Scan your fingerprint to verify',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );

      if (ok) {
        await _validateSavedMpinAndNavigate();
      } else {
        _showSnackBar('Biometric authentication failed');
      }
    } catch (e) {
      log("Biometric error: $e");
      _showSnackBar('Biometric error: $e');
    }
  }

  /// Go directly to SetNewPin screen
  Future<void> _onSetPinPressed() async {
    final mobileNo = storage.read('mobile');
    if (mobileNo == null || mobileNo.toString().isEmpty) {
      popToast("Mobile number not found", 4, Colors.white, ColorsR.appColorRed);
      return;
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SetNewPinScreen(mobile: mobileNo)),
    );
  }

  /// Login using entered mPIN
  Future<void> _loginWithMpin() async {
    final enteredMpin = mpinController.text.trim();

    // strict: exactly 4 numeric
    if (enteredMpin.length != 4 || !RegExp(r'^\d{4}$').hasMatch(enteredMpin)) {
      _showSnackBar('Please enter your 4-digit MPIN');
      return;
    }

    final String? registerId = storage.read('registerId');
    final String? accessToken = storage.read('accessToken');
    final String deviceId = storage.read('deviceId') ?? '';
    final String deviceName = storage.read('deviceName') ?? '';

    if (registerId == null || registerId.isEmpty) {
      _showSnackBar('Registration ID not found. Please re-register.');
      return;
    }
    if (accessToken == null || accessToken.isEmpty) {
      _showSnackBar('Access token not found. Please re-login.');
      return;
    }

    try {
      final url = Uri.parse('${Constant.apiEndpoint}verify-mpin');
      final response = await http.post(
        url,
        headers: {
          'deviceId': deviceId,
          'deviceName': deviceName,
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode({
          "registerId": registerId,
          "pinNo": int.tryParse(enteredMpin),
        }),
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        if (responseData['status'] == true) {
          _showSnackBar('Login successful!');
          await fetchAndSaveUserDetails(registerId);
          _navigateToHome();
        } else {
          _showSnackBar(
            responseData['message'] ?? 'Incorrect mPIN. Please try again.',
          );
        }
      } else {
        log(
          "❌ MPIN Verification Failed: ${response.statusCode} => ${response.body}",
        );
        _showSnackBar('Failed to verify mPIN. Please try again later.');
      }
    } catch (e) {
      log("❌ Exception during MPIN verification: $e");
      _showSnackBar('An error occurred during mPIN verification: $e');
    }
  }

  /// Validate saved mPIN (used after biometric success)
  Future<void> _validateSavedMpinAndNavigate() async {
    final String? registerId = storage.read('registerId');
    if (registerId == null || registerId.isEmpty) {
      _showSnackBar('Registration ID not found. Please re-register.');
      return;
    }
    await fetchAndSaveUserDetails(registerId);
    _navigateToHome();
  }

  Future<void> fetchAndSaveUserDetails(String registerId) async {
    final url = Uri.parse('${Constant.apiEndpoint}user-details-by-register-id');
    final String accessToken = storage.read('accessToken') ?? '';

    try {
      final response = await http.post(
        url,
        headers: {
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode({"registerId": registerId}),
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        final info = responseData['info'];
        storage.write('userId', info['userId']);
        storage.write('fullName', info['fullName']);
        storage.write('emailId', info['emailId']);
        storage.write('mobileNo', info['mobileNo']);
        storage.write('mobileNoEnc', info['mobileNoEnc']);
        storage.write('walletBalance', info['walletBalance']?.toString());
        storage.write('profilePicture', info['profilePicture']);
        storage.write('accountStatus', info['accountStatus']);
        storage.write('betStatus', info['betStatus']);
      } else {
        log(
          "❌ Failed user details: ${response.statusCode} => ${response.body}",
        );
      }
    } catch (e) {
      log("❌ Exception fetching user details: $e");
    }
  }

  void _navigateToHome() {
    storage.write('is_logged_in', true);
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    mpinController.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brandRed = ColorsR.appColorRed;
    final softGrey = const Color(0xFF8B8F97);

    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FB),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 50),

              // Title + right lock icon
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MPIN LOGIN',
                          style: GoogleFonts.poppins(
                            color: brandRed,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Login with your MPIN',
                          style: TextStyle(color: softGrey, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.lock_outline_rounded,
                    color: brandRed.withOpacity(.95),
                    size: 40,
                  ),
                ],
              ),

              const SizedBox(height: 108),

              // MPIN pill (4 slots)
              _PinPill(
                controller: mpinController,
                focusNode: _pinFocus,
                brandRed: brandRed,
                softGrey: softGrey,
              ),

              const SizedBox(height: 10),

              // Forgot MPIN? (right aligned)
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: _onSetPinPressed,
                  child: const Text(
                    'Forgot MPIN?',
                    style: TextStyle(
                      color: Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

              const Spacer(),

              // MPIN LOGIN CTA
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
                      onPressed: _loginWithMpin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brandRed,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        textStyle: const TextStyle(
                          fontSize: 16,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(
                        'MPIN LOGIN',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Fingerprint UI hidden while disabled
              if (kBiometricEnabled) ...[
                const SizedBox(height: 8),
                Center(
                  child: GestureDetector(
                    onTap: _tryBiometricAuth,
                    child: const Icon(Icons.fingerprint, size: 48),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(
                  child: Text(
                    "Use fingerprint to login",
                    style: TextStyle(color: Colors.blueGrey),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Custom 4-digit MPIN pill (no external package)
class _PinPill extends StatelessWidget {
  const _PinPill({
    required this.controller,
    required this.focusNode,
    required this.brandRed,
    required this.softGrey,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Color brandRed;
  final Color softGrey;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => focusNode.requestFocus(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        height: 84,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Visual overlay (stars + underlines)
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (_, value, __) {
                    final text = value.text;
                    final items = <Widget>[];
                    for (int i = 0; i < 4; i++) {
                      final hasChar = i < text.length && text[i].isNotEmpty;
                      final isActive = i == text.length && text.length < 4;
                      items.add(
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                hasChar ? '*' : ' ',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: softGrey,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                height: 2,
                                color: isActive
                                    ? brandRed
                                    : softGrey.withOpacity(.55),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (i != 3) items.add(const SizedBox(width: 16));
                    }
                    return Row(children: items);
                  },
                ),
              ),
            ),

            // Transparent TextField to receive input
            Opacity(
              opacity: 0.0,
              child: TextField(
                focusNode: focusNode,
                controller: controller,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}