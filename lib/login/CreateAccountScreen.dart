import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:funmatka/Login/LoginScreen.dart';
import 'package:funmatka/SetMPIN/SetPinScreen.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../ulits/ColorsR.dart';
import '../components/app_error_dialog.dart'; // make sure path is correct

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  final storage = GetStorage();

  late final String mobile;

  // Must start with a letter, be 3–20 chars, only letters/digits, and include at least one digit
  final RegExp _usernameRe = RegExp(r'^(?=.*\d)[A-Za-z][A-Za-z0-9]{2,19}$');

  @override
  void initState() {
    super.initState();
    mobile = storage.read('mobile') ?? '';
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _onContinue() async {
    final fullName = _fullNameController.text.trim();
    final username = _usernameController.text.trim(); // keep user's case
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    // Full name required
    if (fullName.isEmpty) {
      await showAppErrorDialog(context, message: 'Please enter your full name');
      return;
    }

    // Username required
    if (username.isEmpty) {
      await showAppErrorDialog(context, message: 'Please enter a username');
      return;
    }

    // Password required
    if (password.isEmpty) {
      await showAppErrorDialog(context, message: 'Please enter a password');
      return;
    }

    // Check if password is exactly 6 digits
    if (!RegExp(r'^\d{6}$').hasMatch(password)) {
      await showAppErrorDialog(context, message: 'Password must be exactly 6 digits');
      return;
    }

    // Confirm password required
    if (confirmPassword.isEmpty) {
      await showAppErrorDialog(context, message: 'Please confirm your password');
      return;
    }

    // Password and confirm password must match
    if (password != confirmPassword) {
      await showAppErrorDialog(context, message: 'Passwords do not match');
      return;
    }

    // Mobile must exist (safety)
    if (mobile.isEmpty) {
      await showAppErrorDialog(
        context,
        message: 'Mobile number not found. Please sign in again.',
      );
      // Back to sign-in
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const EnterMobileScreen()),
      );
      return;
    }

    // All good -> save & navigate
    storage.write('fullName', fullName);
    storage.write('username', username); // preserve casing
    storage.write('mobile', mobile);
    storage.write('password', password); // save password for registration

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const SetPinScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color brandRed = ColorsR.appColorRed; // no ??
    final Color softGrey = const Color(0xFF8B8F97);

    InputDecoration _pillDecoration(String hint, {IconData? suffixIcon}) => InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.poppins(
        color: softGrey.withOpacity(.9),
        fontSize: 15,
      ),
      border: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      suffixIcon: suffixIcon != null
          ? Padding(
              padding: const EdgeInsets.only(right: 12.0),
              child: Icon(
                suffixIcon,
                color: softGrey.withOpacity(.9),
              ),
            )
          : null,
      suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    );

    BoxDecoration _pillBox() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A000000),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FB),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 55),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SIGN UP',
                          style: GoogleFonts.poppins(
                            color: brandRed,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Create your new account',
                          style: GoogleFonts.poppins(
                            color: softGrey,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.person_outline_rounded,
                    color: brandRed.withOpacity(.95),
                    size: 44,
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // Full name
              Container(
                decoration: _pillBox(),
                child: TextField(
                  controller: _fullNameController,
                  textInputAction: TextInputAction.next,
                  cursorColor: brandRed,
                  decoration: _pillDecoration('Full name', suffixIcon: Icons.person_outline_rounded),
                ),
              ),

              const SizedBox(height: 16),

              // Username (restrict to A–Z a–z 0–9; NO lowercasing)
              Container(
                decoration: _pillBox(),
                child: TextField(
                  controller: _usernameController,
                  textInputAction: TextInputAction.next,
                  cursorColor: brandRed,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                    LengthLimitingTextInputFormatter(20),
                  ],
                  decoration: _pillDecoration('Username', suffixIcon: Icons.person_outline_rounded),
                ),
              ),

              const SizedBox(height: 16),

              // Password
              Container(
                decoration: _pillBox(),
                child: TextField(
                  controller: _passwordController,
                  textInputAction: TextInputAction.next,
                  cursorColor: brandRed,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: _pillDecoration('6-digit Password', suffixIcon: Icons.lock_outline_rounded),
                ),
              ),

              // const SizedBox(height: 2),
              // Text(
              //   'Password must be exactly 6 digits',
              //   style: GoogleFonts.poppins(
              //     color: softGrey.withOpacity(.7),
              //     fontSize: 12,
              //   ),
              // ),

              const SizedBox(height: 16),

              // Confirm Password
              Container(
                decoration: _pillBox(),
                child: TextField(
                  controller: _confirmPasswordController,
                  textInputAction: TextInputAction.done,
                  cursorColor: brandRed,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: _pillDecoration('Confirm 6-digit Password', suffixIcon: Icons.lock_outline_rounded),
                  onSubmitted: (_) => _onContinue(),
                ),
              ),

              const Spacer(),
            ],
          ),
        ),
      ),

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
                      onPressed: _onContinue, // validate -> popup / navigate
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
                      child: const Text('CONTINUE'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}