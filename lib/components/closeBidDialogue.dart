import 'package:flutter/material.dart';

import '../ulits/ColorsR.dart'; // path as per your project

void closeBidDialogue({
  required BuildContext context,
  required String gameName,
  required String openResultTime,
  required String openBidLastTime,
  required String closeResultTime,
  required String closeBidLastTime,
}) {
  final Color brandRed = ColorsR.appColorRed; // #D24A45
  final Color softGrey = const Color(0xFF8B8F97);
  final Color surface = Theme.of(context).colorScheme.surface;
  final Color onSurface = Theme.of(
    context,
  ).colorScheme.onSurface.withOpacity(0.92);

  String _safe(String v) => (v.trim().isEmpty) ? "— — : — —" : v;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) {
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header with soft brand tint + icon
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [brandRed.withOpacity(.08), surface],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: brandRed.withOpacity(.12)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.hourglass_disabled_rounded,
                            color: brandRed,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Bidding is closed for today",
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 6),
                              // FULL game name (no ellipsis)
                              Text(
                                gameName,
                                softWrap: true,
                                maxLines: null,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),
                  _sectionPill("OPEN", brandRed),
                  const SizedBox(height: 8),
                  _timeRow(
                    icon: Icons.event_available_rounded,
                    label: "Open Result Time",
                    value: _safe(openResultTime),
                    labelColor: softGrey,
                    valueColor: onSurface,
                    brand: brandRed,
                  ),
                  const SizedBox(height: 6),
                  _timeRow(
                    icon: Icons.timer_rounded,
                    label: "Open Bid Last Time",
                    value: _safe(openBidLastTime),
                    labelColor: softGrey,
                    valueColor: onSurface,
                    brand: brandRed,
                  ),

                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: softGrey.withOpacity(.18),
                  ),
                  const SizedBox(height: 12),

                  _sectionPill("CLOSE", brandRed),
                  const SizedBox(height: 8),
                  _timeRow(
                    icon: Icons.event_busy_rounded,
                    label: "Close Result Time",
                    value: _safe(closeResultTime),
                    labelColor: softGrey,
                    valueColor: onSurface,
                    brand: brandRed,
                  ),
                  const SizedBox(height: 6),
                  _timeRow(
                    icon: Icons.timer_off_rounded,
                    label: "Close Bid Last Time",
                    value: _safe(closeBidLastTime),
                    labelColor: softGrey,
                    valueColor: onSurface,
                    brand: brandRed,
                  ),

                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brandRed,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .3,
                        ),
                      ),
                      child: const Text("OK"),
                    ),
                  ),
                ],
              ),
            ),

            // Close icon (top-right)
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                splashRadius: 22,
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: softGrey),
                tooltip: 'Close',
              ),
            ),
          ],
        ),
      );
    },
  );
}

/* ---------- helpers ---------- */

Widget _sectionPill(String text, Color brand) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: brand.withOpacity(.08),
      border: Border.all(color: brand.withOpacity(.22)),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: brand,
        fontSize: 12.5,
        fontWeight: FontWeight.w900,
        letterSpacing: .4,
      ),
    ),
  );
}

Widget _timeRow({
  required IconData icon,
  required String label,
  required String value,
  required Color labelColor,
  required Color valueColor,
  required Color brand,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: brand.withOpacity(.08),
          shape: BoxShape.circle,
          border: Border.all(color: brand.withOpacity(.18)),
        ),
        child: Icon(icon, size: 18, color: brand),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: labelColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              softWrap: true,
              maxLines: null,
              style: TextStyle(
                color: valueColor,
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
