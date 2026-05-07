import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;

import '../ulits/Constents.dart';

class BankDetailsFragment extends StatefulWidget {
  const BankDetailsFragment({super.key});

  @override
  State<BankDetailsFragment> createState() => _BankDetailsFragmentState();
}

class _BankDetailsFragmentState extends State<BankDetailsFragment> {
  // Controllers
  final nameController = TextEditingController();
  final accNumberController = TextEditingController();
  final confirmAccNumberController = TextEditingController();
  final ifscController = TextEditingController();
  final bankNameController = TextEditingController();
  final bankDetailsController = TextEditingController();

  final String token = (GetStorage().read("accessToken") ?? '').toString();
  bool _submitting = false;

  // Theme palette (close to the screenshot)
  static const _surface = Color(0xFFF9F9FB);
  static const _brandRed = Color(0xFFE74C3C);
  static const _outline = Color(0xFF364152); // deep grey-blue

  @override
  void dispose() {
    nameController.dispose();
    accNumberController.dispose();
    confirmAccNumberController.dispose();
    ifscController.dispose();
    bankNameController.dispose();
    bankDetailsController.dispose();
    super.dispose();
  }

  // --- Validation ---
  String? _validate() {
    if (nameController.text.trim().isEmpty)
      return "Please enter account holder name.";
    if (accNumberController.text.trim().isEmpty)
      return "Please enter account number.";
    if (confirmAccNumberController.text.trim().isEmpty)
      return "Please confirm account number.";
    if (accNumberController.text.trim() !=
        confirmAccNumberController.text.trim()) {
      return "Account numbers do not match.";
    }
    if (ifscController.text.trim().isEmpty) return "Please enter IFSC code.";
    // Simple IFSC check (4 letters + 0 + 6 digits)
    final r = RegExp(r'^[A-Za-z]{4}0[0-9A-Za-z]{6}$');
    if (!r.hasMatch(ifscController.text.trim()))
      return "Enter a valid IFSC code.";
    if (bankNameController.text.trim().isEmpty)
      return "Please enter bank name.";
    if (bankDetailsController.text.trim().isEmpty)
      return "Please enter bank details.";
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    final err = _validate();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }

    final String url = '${Constant.apiEndpoint}user-bank-details';
    final String registerId = (GetStorage().read("registerId") ?? '')
        .toString();

    if (registerId.isEmpty || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Auth missing. Please log in again.")),
      );
      return;
    }

    final body = {
      "registerId": registerId,
      "accountHolderName": nameController.text.trim(),
      "accountNumber": accNumberController.text.trim(),
      "ifscCode": ifscController.text.trim().toUpperCase(),
      "bankName": bankNameController.text.trim(),
      "bankDetails": bankDetailsController.text.trim(), // e.g., branch, address
    };

    setState(() => _submitting = true);
    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {
          'deviceId': 'qwert',
          'deviceName': 'sm2233',
          'accessStatus': '1',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && (data['status'] == true)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['msg']?.toString() ?? "Bank details saved."),
            ),
          );
          _clearAll();
          if (mounted) Navigator.pop(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['msg']?.toString() ?? "Failed to save details.",
              ),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Server error: ${res.statusCode}")),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Something went wrong: $e")));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _clearAll() {
    nameController.clear();
    accNumberController.clear();
    confirmAccNumberController.clear();
    ifscController.clear();
    bankNameController.clear();
    bankDetailsController.clear();
  }

  // --- UI ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        centerTitle: false,
        leadingWidth: 50,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: _brandRed,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
        title: const Text(
          "Add Bank",
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            children: [
              // Fields (pill style with right circular icon)
              _pillField(
                controller: nameController,
                hint: "Account Holder Name",
                suffixIcon: Icons.person_outline,
                keyboardType: TextInputType.name,
              ),
              _pillField(
                controller: accNumberController,
                hint: "Account Number",
                suffixIcon: Icons.calculate_outlined,
                keyboardType: TextInputType.number,
              ),
              _pillField(
                controller: confirmAccNumberController,
                hint: "Confirm Account Number",
                suffixIcon: Icons.calculate_outlined,
                keyboardType: TextInputType.number,
              ),
              _pillField(
                controller: ifscController,
                hint: "IFSC Code",
                suffixIcon: Icons.password_outlined,
                textCapitalization: TextCapitalization.characters,
              ),
              _pillField(
                controller: bankNameController,
                hint: "Bank Name",
                suffixIcon: Icons.account_balance,
              ),
              _pillField(
                controller: bankDetailsController,
                hint: "Bank Details",
                suffixIcon: Icons.account_balance_outlined,
              ),

              const SizedBox(height: 18),

              // Submit (big rounded pill)
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandRed,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: .4,
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.4,
                          ),
                        )
                      : const Text("SUBMIT"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // One pill input matching the screenshot
  Widget _pillField({
    required TextEditingController controller,
    required String hint,
    required IconData suffixIcon,
    bool requiredMark = false,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    final field = TextField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      cursorColor: _brandRed,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(32),
          borderSide: const BorderSide(color: _outline, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(32),
          borderSide: const BorderSide(color: _outline, width: 1.6),
        ),
        // Right circular suffix like design
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Container(
            width: 40,
            height: 40,
            margin: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: _surface,
              shape: BoxShape.circle,
              border: Border.all(color: _outline, width: 1.2),
            ),
            child: Icon(suffixIcon, color: _outline, size: 22),
          ),
        ),
        suffixIconConstraints: const BoxConstraints(
          minHeight: 40,
          minWidth: 40,
        ),
      ),
    );

    if (!requiredMark) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: field,
      );
    }

    // little red blob at left (required marker) like screenshot
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          field,
          const Positioned(left: -8, top: 18, child: _RedDrop()),
        ],
      ),
    );
  }
}

// Tiny red drop-like marker
class _RedDrop extends StatelessWidget {
  const _RedDrop();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _DropPainter(), size: const Size(16, 20));
  }
}

class _DropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFE74C3C);
    final path = Path()
      ..moveTo(size.width * .5, 0)
      ..quadraticBezierTo(
        size.width,
        size.height * .35,
        size.width * .75,
        size.height * .7,
      )
      ..quadraticBezierTo(
        size.width * .5,
        size.height,
        size.width * .25,
        size.height * .7,
      )
      ..quadraticBezierTo(0, size.height * .35, size.width * .5, 0)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
