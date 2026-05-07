import 'package:flutter/material.dart';

import 'BidHistory/BidHistoryScreen.dart';
import 'KingJackpotBidHis/KingJackpotHistoryScreen.dart';
import 'KingStartlineBidHis/KingStarlineBidHistoryScreen.dart';

class BidScreen extends StatelessWidget {
  BidScreen({super.key});

  // THEME
  static const Color _surface = Color(0xFFF9F9FB);
  static const Color _ink = Colors.black87;
  static const Color _brand = Color(0xFFE74C3C);

  final List<_BidOption> bidOptions = [
    _BidOption(
      "Bid History",
      "You can view your market bid history",
      Icons.trending_up,
    ),
    _BidOption(
      "Fun Starline Bid History",
      "You can view your starline bid history",
      Icons.account_balance,
    ),
    _BidOption(
      "Fun Jackpot Bid History",
      "You can view your jackpot bid history",
      Icons.attach_money,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: ListView.builder(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
        itemCount: bidOptions.length,
        itemBuilder: (context, index) {
          final item = bidOptions[index];

          // slight variety in accents per card (no data model changes)
          final Color strip = [
            const Color(0xFFE74C3C),
            const Color(0xFF3F51B5),
            const Color(0xFF00BCD4),
          ][index % 3];
          final List<Color> grad = [
            const [Color(0xFFFF6B6B), Color(0xFFE74C3C)],
            const [Color(0xFF5C6BC0), Color(0xFF3949AB)],
            const [Color(0xFF00C6FF), Color(0xFF00A8FF)],
          ][index % 3];

          return _BidCard(
            title: item.title,
            subtitle: item.subtitle,
            icon: item.icon,
            stripColor: strip,
            gradient: grad,
          );
        },
      ),
    );
  }
}

class _BidOption {
  final String title;
  final String subtitle;
  final IconData icon;
  _BidOption(this.title, this.subtitle, this.icon);
}

class _BidCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color stripColor;
  final List<Color> gradient;
  const _BidCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.stripColor,
    required this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        // keep your existing routing exactly as-is
        if (title == "Bid History") {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => BidHistoryPage()));
        }
        if (title == "Fun Starline Bid History") {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => KingStarlineBidHistoryScreen()),
          );
        }
        if (title == "Fun Jackpot Bid History") {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => KingJackpotHistoryScreen()));
        }
      },

      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFECECEC)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // left color strip
            Positioned.fill(
              left: 0,
              right: null,
              child: Container(
                width: 8,
                decoration: BoxDecoration(
                  color: stripColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(14),
                    bottomLeft: Radius.circular(14),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16 + 8, 14, 12, 14),
              child: Row(
                children: [
                  // gradient circular icon
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: gradient,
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
                    child: Center(
                      child: Icon(icon, color: Colors.white, size: 26),
                    ),
                  ),
                  const SizedBox(width: 14),
                  // texts
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // trailing chevron in soft capsule
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F2F6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 16,
                      color: Colors.black45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
