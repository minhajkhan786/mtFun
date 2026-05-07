import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../Helper/UserController.dart'; // <- make sure path sahi ho

class WithdrawInfoScreen extends StatelessWidget {
  WithdrawInfoScreen({super.key});

  // Controller (reuse if already registered)
  final UserController userController = Get.isRegistered<UserController>()
      ? Get.find<UserController>()
      : Get.put(UserController());

  // ⚠️ EDIT THIS if your field name differs.
  // Expecting something like: RxString supportWhatsapp = '9196...'.obs;
  String _controllerPhone() {
    try {
      final v = userController.contactWhatsappNo.value
          .trim(); // <- change if needed
      return v.isNotEmpty ? v : _fallbackPhone;
    } catch (_) {
      return _fallbackPhone;
    }
  }

  static const String _fallbackPhone = ''; // safety fallback

  // wa.me expects digits only with country code (no +, no spaces)
  String _normalizeForWa(String raw, {String defaultCountryCode = '91'}) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return _fallbackPhone;
    // If user passes only 10-digit Indian mobile, prefix country code
    if (digits.length == 10) return '$defaultCountryCode$digits';
    return digits;
  }

  Future<void> _openWhatsApp(BuildContext context) async {
    final phone = _normalizeForWa(_controllerPhone());
    final uri = Uri.parse('https://wa.me/$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showSnack(context, 'WhatsApp open nahi ho paya 😕');
    }
  }

  void _copyNumber(BuildContext context) async {
    final phone = _normalizeForWa(_controllerPhone());
    await Clipboard.setData(ClipboardData(text: phone));
    _showSnack(context, 'Number copied');
  }

  static void _showSnack(BuildContext c, String msg) {
    ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = const Color(0xFFF6F7FB);
    final primary = const Color(0xFFD24A45);
    final border = const Color(0xFFE5E7EB);
    const radius = 18.0;

    Widget sectionTitle(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        t,
        textAlign: TextAlign.left,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
    );

    Widget bullet(String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('👍  ', style: TextStyle(fontSize: 16)),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5))),
      ],
    );

    Widget card(Widget child) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.04),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        centerTitle: true,
        elevation: 0.4,
        backgroundColor: Colors.white,
        title: const Text(
          "Withdraw Information",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Guidelines
            card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Important Guidelines",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey.shade900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  bullet(
                    "If UserEntered Wrong Bank Details MatkaFun Is Not Responsible.",
                  ),
                  const SizedBox(height: 8),
                  bullet(
                    "Before requesting withdraw, re-check your bank details.",
                  ),
                  const SizedBox(height: 8),
                  bullet(
                    "After withdraw request, if there is no valid wallet balance, the request will be auto declined.",
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // WhatsApp contact (reactive text via Obx)
            card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle("Need Help? Chat on WhatsApp"),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: Image.asset(
                            "assets/images/ic_whatsapp.png",
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.chat, color: Colors.green),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Show number from controller, fallback if empty
                        Expanded(
                          child: Obx(() {
                            // ⚠️ change property name here if needed
                            String raw = '';
                            try {
                              raw = userController.contactWhatsappNo.value;
                            } catch (_) {
                              raw = _fallbackPhone;
                            }
                            final display = _normalizeForWa(raw);
                            return Text(
                              display,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            );
                          }),
                        ),
                        TextButton(
                          onPressed: () => _copyNumber(context),
                          child: const Text("COPY"),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 46,
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _openWhatsApp(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.send_rounded, color: Colors.white),
                      label: const Text(
                        "Chat on WhatsApp",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Unfair bets
            card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    "Unfair Bets",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 6),
                  Text(
                    "If admin finds any unfair bets, blocking of digits, canning or match-fix bets, admin has all rights to take necessary action to block the user.",
                    style: TextStyle(fontSize: 14.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Cheating
            card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    "Cheating / Misuse",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 6),
                  Text(
                    "If admin finds any cheating, hacking, phishing, admin has all rights to take necessary action to block the user.",
                    style: TextStyle(fontSize: 14.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                "Play fair • Withdraw safely",
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
