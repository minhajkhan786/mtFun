import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../ulits/ColorsR.dart'; // keep your brand color source

class BidConfirmationDialog extends StatelessWidget {
  final String gameTitle;
  final String gameDate;
  final List<Map<String, String>> bids;
  final int totalBids;
  final int totalBidsAmount;
  final int walletBalanceBeforeDeduction;
  final String? walletBalanceAfterDeduction;
  final String gameId;
  final String gameType;
  final VoidCallback onConfirm;

  const BidConfirmationDialog({
    Key? key,
    required this.gameTitle,
    required this.gameDate,
    required this.bids,
    required this.totalBids,
    required this.totalBidsAmount,
    required this.walletBalanceBeforeDeduction,
    this.walletBalanceAfterDeduction,
    required this.gameId,
    required this.gameType,
    required this.onConfirm,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final Color brand = ColorsR.appColorRed; // #D24A45
    const Color softGrey = Color(0xFF8B8F97);
    const Color sheetBg = Color(0xFFF7F8FA);
    const Color cardBg = Colors.white;

    final int walletAfter =
        int.tryParse(walletBalanceAfterDeduction ?? '') ??
        (walletBalanceBeforeDeduction - totalBidsAmount);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Stack(
        children: [
          // Frosted sheet
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
              child: Container(
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.86,
                      minWidth: 300,
                      maxWidth: 420,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(16, 16, 56, 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [brand, brand.withOpacity(.9)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                gameTitle,
                                textAlign: TextAlign.center,
                                softWrap: true,
                                maxLines: 3,
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  letterSpacing: .2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                gameDate,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  color: Colors.white.withOpacity(.95),
                                  fontWeight: FontWeight.w500,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _pill(
                                    icon: Icons.confirmation_number_rounded,
                                    label: "ID: $gameId",
                                  ),
                                  _pill(
                                    icon: Icons.category_rounded,
                                    label: gameType.toUpperCase(),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Content
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sectionTitle('Your Bids', softGrey),

                                // Bids list card
                                Container(
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x12000000),
                                        blurRadius: 10,
                                        offset: Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    children: [
                                      _listHeader(softGrey),
                                      const Divider(height: 1),
                                      _bidList(context, softGrey, brand),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 16),

                                _sectionTitle('Summary', softGrey),

                                // Summary card
                                Container(
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x12000000),
                                        blurRadius: 10,
                                        offset: Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  child: Column(
                                    children: [
                                      _kv(
                                        'Total Bids',
                                        _fmtInt(totalBids),
                                        softGrey: softGrey,
                                      ),
                                      _kv(
                                        'Total Amount',
                                        _money(totalBidsAmount),
                                        softGrey: softGrey,
                                      ),
                                      _kv(
                                        'Wallet Before',
                                        _money(walletBalanceBeforeDeduction),
                                        softGrey: softGrey,
                                      ),
                                      _kv(
                                        'Wallet After',
                                        _money(walletAfter),
                                        softGrey: softGrey,
                                        valueColor: walletAfter < 0
                                            ? brand
                                            : Colors.black,
                                        isBold: true,
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 12),

                                // Note
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF3F3),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFFFD1D1),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    'Note: Bid once played cannot be cancelled.',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12.5,
                                      color: brand,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Sticky actions
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: brand, width: 1.2),
                                    foregroundColor: brand,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(28),
                                    ),
                                  ),
                                  child: Text(
                                    'Cancel',
                                    style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(28),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x33000000),
                                        blurRadius: 12,
                                        offset: Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: SizedBox(
                                    height: 48,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        Navigator.of(context).pop();
                                        onConfirm();
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: brand,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            28,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        'Submit',
                                        style: GoogleFonts.poppins(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: .3,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Close button (floating, top-right)
          Positioned(
            right: 6,
            top: 6,
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white24,
                ),
                child: IconButton(
                  splashRadius: 22,
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===== helpers & sub-widgets =====

  static String _fmtInt(int n) => NumberFormat.decimalPattern().format(n);

  static String _money(num n) => "₹ ${NumberFormat.decimalPattern().format(n)}";

  Widget _sectionTitle(String title, Color softGrey) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: GoogleFonts.poppins(
        color: softGrey,
        fontWeight: FontWeight.w700,
        fontSize: 13.5,
      ),
    ),
  );

  Widget _pill({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: .2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _listHeader(Color softGrey) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              'Digit',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: softGrey,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Amount',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: softGrey,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              'Type',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: softGrey,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bidList(BuildContext context, Color softGrey, Color brand) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.34,
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: bids.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final bid = bids[index];
          final displayPoints = bid['points'] ?? bid['amount'] ?? '';
          final type = (bid['type'] ?? '').toUpperCase();
          final isAlt = index.isOdd;

          return Container(
            color: isAlt ? const Color(0xFFFAFAFD) : Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    bid['digit'] ?? '',
                    style: GoogleFonts.poppins(
                      fontSize: 14.5,
                      color: Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    _money(int.tryParse(displayPoints) ?? 0),
                    style: GoogleFonts.poppins(
                      fontSize: 14.5,
                      color: Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: brand.withOpacity(.08),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: brand.withOpacity(.25)),
                      ),
                      child: Text(
                        type,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: brand,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _kv(
    String k,
    String v, {
    required Color softGrey,
    Color? valueColor,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            k,
            style: GoogleFonts.poppins(
              fontSize: 13.5,
              color: softGrey,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            v,
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
              color: valueColor ?? Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}
