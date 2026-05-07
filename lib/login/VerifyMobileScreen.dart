// lib/Login/VerifyMobileScreen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/Helper/Toast.dart';
import 'package:funmatka/HomeScreen/HomeScreen.dart';
import 'package:funmatka/Login/LoginScreen.dart'; // EnterMobileScreen
import 'package:funmatka/Login/LoginWithMpinScreen.dart';
import 'package:funmatka/ulits/ColorsR.dart';
import 'package:funmatka/ulits/Constents.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

/// ======================================================================
/// MODEL
/// ======================================================================

class AuthResponse {
  final bool status;
  final String msg;
  final AuthInfo? info;

  AuthResponse({required this.status, required this.msg, this.info});

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(
      status: json['status'] as bool,
      msg: (json['msg'] ?? json['message'] ?? '').toString(),
      info: json['info'] == null
          ? null
          : AuthInfo.fromJson(json['info'] as Map<String, dynamic>),
    );
  }
}

class AuthInfo {
  final String? registerId;
  final String? accessToken;

  AuthInfo({this.registerId, this.accessToken});

  factory AuthInfo.fromJson(Map<String, dynamic> json) {
    return AuthInfo(
      registerId: json['registerId']?.toString(),
      accessToken: json['accessToken']?.toString(),
    );
  }
}

/// ======================================================================
/// API SERVICE
/// ======================================================================

class ApiService {
  final Map<String, String> _baseHeaders = const {
    'deviceId': 'qwert',
    'deviceName': 'sm2233',
    'accessStatus': '1',
    'Content-Type': 'application/json',
  };

  Future<AuthResponse> registerWithPassword({
    required String fullName,
    required String mobileNo,
    required String password,
    required String securityPin,
  }) async {
    final Uri url = Uri.parse('${Constant.apiEndpoint}user-register');
    final Map<String, dynamic> requestBody = {
      "fullName": fullName,
      "mobileNo": mobileNo,
      "password": password,
      "password_confirmation": password,
      "security_pin": securityPin,
    };

    try {
      final response = await http.post(
        url,
        headers: _baseHeaders,
        body: jsonEncode(requestBody),
      );
      log("📥 register: ${response.statusCode} - ${response.body}");
      final json = jsonDecode(response.body);
      return AuthResponse.fromJson(json);
    } catch (e) {
      log("❌ register error: $e");
      return AuthResponse(status: false, msg: "Registration failed.");
    }
  }
}

/// ======================================================================
/// VIEWMODEL
/// ======================================================================

class VerifyMobileViewModel extends ChangeNotifier {
  final ApiService _apiService = ApiService();
  final GetStorage _storage = GetStorage();

  bool _isVerifying = false;
  String? _errorMessage;
  String? _successMessage;
  bool _registrationSuccessful = false;

  bool get isVerifying => _isVerifying;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;
  bool get registrationSuccessful => _registrationSuccessful;

  void _clearMessages() {
    _errorMessage = null;
    _successMessage = null;
  }

  void clearErrorMessage() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearSuccessMessage() {
    _successMessage = null;
    notifyListeners();
  }

  Future<void> registerUser() async {
    _clearMessages();
    _registrationSuccessful = false;

    final mobile = _storage.read('mobile')?.toString();
    final name = _storage.read('username')?.toString() ?? 'User';
    final mpin = _storage.read('user_mpin')?.toString();
    final password = _storage.read('password')?.toString();

    if (mobile == null || mpin == null || password == null || 
        mobile.isEmpty || mpin.isEmpty || password.isEmpty) {
      _errorMessage = "Missing data. Please restart registration.";
      notifyListeners();
      return;
    }

    _isVerifying = true;
    notifyListeners();

    try {
      final AuthResponse response = await _apiService.registerWithPassword(
        fullName: name,
        mobileNo: mobile,
        password: password,
        securityPin: mpin,
      );

      if (response.status) {
        final token = response.info?.accessToken;
        final regId = response.info?.registerId;

        log("💾 Saving token: $token");
        log("💾 Saving registerId: $regId");

        if (token != null && regId != null) {
          _storage.write('accessToken', token);
          _storage.write('registerId', regId);
        } else {
          log("⚠️ Registration success but Token/ID missing in response info");
        }
        _successMessage = response.msg;
        _registrationSuccessful = true;
      } else {
        _errorMessage = response.msg;
      }
    } catch (e) {
      _errorMessage = "Error during registration: ${e.toString()}";
    } finally {
      _isVerifying = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }
}

/// ======================================================================
/// VIEW (SCREEN) — UI matches your screenshot
/// ======================================================================

class VerifyMobileScreen extends StatelessWidget {
  const VerifyMobileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => VerifyMobileViewModel(),
      child: const _VerifyMobileScreenContent(),
    );
  }
}

class _VerifyMobileScreenContent extends StatefulWidget {
  const _VerifyMobileScreenContent();

  @override
  State<_VerifyMobileScreenContent> createState() =>
      _VerifyMobileScreenContentState();
}

class _VerifyMobileScreenContentState
    extends State<_VerifyMobileScreenContent> {
  final GetStorage storage = GetStorage();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vm = Provider.of<VerifyMobileViewModel>(context, listen: false);
      vm.addListener(() {
        if (!mounted) return;

        if (vm.errorMessage != null) {
          popToast(vm.errorMessage!, 4, Colors.white, ColorsR.appColorRed);

          final msg = vm.errorMessage!.toLowerCase();
          if (msg.contains("already registered")) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const EnterMobileScreen()),
            );
          } else if (msg.contains("login with mpin")) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const LoginWithMpinScreen()),
            );
          }

          vm.clearErrorMessage();
        }

        if (vm.successMessage != null) {
          popToast(vm.successMessage!, 2, Colors.white, Colors.green);
          vm.clearSuccessMessage();

          if (vm.registrationSuccessful) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
            );
          }
        }
      });
      
      // Auto-trigger registration when screen loads
      vm.registerUser();
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<VerifyMobileViewModel>(context);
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
              // Top back (right-aligned like screenshot)
              const SizedBox(height: 50),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Row(
                      children: [
                        Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: brandRed,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'BACK',
                          style: GoogleFonts.poppins(
                            color: brandRed,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 30),

              // Title + right phone icon
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'REGISTERING',
                          style: GoogleFonts.poppins(
                            color: brandRed,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Creating your account',
                          style: GoogleFonts.poppins(
                            color: softGrey,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.app_registration_rounded,
                    color: brandRed.withOpacity(.95),
                    size: 40,
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // Registration status message
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Icon(
                      vm.isVerifying 
                        ? Icons.hourglass_bottom_rounded 
                        : (vm.registrationSuccessful 
                            ? Icons.check_circle_outline 
                            : Icons.info_outline),
                      size: 48,
                      color: vm.isVerifying 
                        ? brandRed 
                        : (vm.registrationSuccessful 
                            ? Colors.green 
                            : brandRed),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      vm.isVerifying 
                        ? 'Please wait while we create your account...' 
                        : (vm.registrationSuccessful 
                            ? 'Registration successful!' 
                            : 'Processing registration...'),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        color: softGrey,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // REGISTER CTA (in case auto-registration fails)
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
                      onPressed: vm.isVerifying ? null : vm.registerUser,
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
                      child: vm.isVerifying
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('REGISTER'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Bottom sign-in text
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Have an account? ',
                    style: GoogleFonts.poppins(color: softGrey, fontSize: 13),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const EnterMobileScreen(),
                      ),
                    ),
                    child: Text(
                      'Sign In',
                      style: GoogleFonts.poppins(
                        color: brandRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}