import 'package:flutter/material.dart';

import '../Helper/TranslationHelper.dart';
import 'AddFundScreen.dart';
import 'BankDetailsFragment.dart';
import 'DepositHistoryPage.dart';
import 'WithdrawScreen.dart';
import 'WithdrawalHistoryPage.dart';

class FundsScreen extends StatelessWidget {
  /// If provided, taps will use this callback (good for FundsFragmentContainer).
  /// If null, taps will push new screens with Navigator.
  final void Function(String title)? onItemTap;
  FundsScreen({super.key, this.onItemTap});

  final TranslationHelper translationHelper = TranslationHelper();

  // Same options; only icons are Material
  final List<_FundOption> fundOptions = const [
    _FundOption(
      title: "Add Fund",
      subtitle: "You can add fund to your wallet",
      icon: Icons.add_card,
      stripColor: Color(0xFF2ECC71),
      gradient: [Color(0xFF2ECC71), Color(0xFF00C853)],
    ),
    _FundOption(
      title: "Withdraw Fund",
      subtitle: "You can withdraw winnings",
      icon: Icons.account_balance_wallet_outlined,
      stripColor: Color(0xFFE74C3C),
      gradient: [Color(0xFFFF6B6B), Color(0xFFE74C3C)],
    ),
    _FundOption(
      title: "Add Bank Details",
      subtitle: "You can add your bank details for withdrawls",
      icon: Icons.account_balance,
      stripColor: Color(0xFF8E2DE2),
      gradient: [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
    ),
    _FundOption(
      title: "Fund Deposit History",
      subtitle: "You can see history of your deposit",
      icon: Icons.calendar_month,
      stripColor: Color(0xFF00BCD4),
      gradient: [Color(0xFF00C6FF), Color(0xFF00A8FF)],
    ),
    _FundOption(
      title: "Fund Withdraw History",
      subtitle: "You can see history of your fund withdrawls",
      icon: Icons.receipt_long,
      stripColor: Color(0xFF3F51B5),
      gradient: [Color(0xFF5C6BC0), Color(0xFF3949AB)],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    const surface = Color(0xFFF9F9FB);

    return SafeArea(
      child: Container(
        color: surface,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          itemCount: fundOptions.length,
          itemBuilder: (context, index) {
            final item = fundOptions[index];
            return _WalletTile(
              item: item,
              onTap: () {
                if (onItemTap == null) {
                  onItemTap!(item.title);
                } else {
                  switch (item.title) {
                    case "Add Fund":
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AddFundScreen(),
                        ),
                      );
                      break;
                    case "Withdraw Fund":
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WithdrawScreen(),
                        ),
                      );
                      break;
                    case "Add Bank Details":
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => BankDetailsFragment(),
                        ),
                      );
                      break;
                    case "Fund Deposit History":
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DepositHistoryPage(),
                        ),
                      );
                      break;
                    case "Fund Withdraw History":
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WithdrawalHistoryPage(),
                        ),
                      );
                      break;
                    default:
                      break;
                  }
                }
              },
            );
          },
        ),
      ),
    );
  }
}

/* ---------------- UI pieces ---------------- */

class _FundOption {
  final String title;
  final String subtitle;
  final IconData icon; // Material icon
  final Color stripColor; // left colored strip
  final List<Color> gradient; // circular icon background

  const _FundOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.stripColor,
    required this.gradient,
  });
}

class _WalletTile extends StatelessWidget {
  final _FundOption item;
  final VoidCallback onTap;
  const _WalletTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        height: 86,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFDADFE6), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x11000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // left colored strip
            Container(
              width: 8,
              height: double.infinity,
              decoration: BoxDecoration(
                color: item.stripColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            const SizedBox(width: 14),

            // gradient circle + centered icon (no weird transforms)
            SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: item.gradient,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x22000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                  Icon(item.icon, color: Colors.white, size: 26),
                ],
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}
