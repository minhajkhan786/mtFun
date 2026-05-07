import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class BidSuccessDialog extends StatelessWidget {
  const BidSuccessDialog({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final Color ok = const Color(0xFF22C55E); // emerald
    final Color okDark = const Color(0xFF16A34A);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Card
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              // soft glassy card
              color: Colors.white.withOpacity(0.96),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 12),
                ),
              ],
              border: Border.all(color: Colors.black.withOpacity(0.04)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Title
                Text(
                  'Bid Placed Successfully!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.black.withOpacity(0.9),
                  ),
                ),
                const SizedBox(height: 8),
                // Subtitle
                Text(
                  'Your bid has been submitted.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.black.withOpacity(0.55),
                  ),
                ),
                const SizedBox(height: 18),
                // Divider
                Container(
                  height: 1,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.06),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // CTA button (gradient)
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: _GradientButton(
                    text: 'OK',
                    start: ok,
                    end: okDark,
                    onTap: () =>
                        Navigator.of(context, rootNavigator: true).pop(),
                  ),
                ),
              ],
            ),
          ),

          // Close (X) button
          Positioned(
            right: 6,
            top: 6,
            child: IconButton(
              tooltip: 'Close',
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                elevation: 0,
              ),
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
            ),
          ),

          // Animated success badge
          Positioned.fill(
            top: -34,
            child: Align(
              alignment: Alignment.topCenter,
              child: _AnimatedBadge(
                size: 68,
                bg: [ok, okDark],
                icon: Icons.check_rounded,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated circular badge with gradient + subtle bounce.
class _AnimatedBadge extends StatefulWidget {
  final double size;
  final List<Color> bg;
  final IconData icon;

  const _AnimatedBadge({
    required this.size,
    required this.bg,
    required this.icon,
  });

  @override
  State<_AnimatedBadge> createState() => _AnimatedBadgeState();
}

class _AnimatedBadgeState extends State<_AnimatedBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  )..forward();
  late final Animation<double> _scale = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutBack,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: widget.bg,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: widget.bg.last.withOpacity(0.35),
              blurRadius: 22,
              spreadRadius: 2,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Center(
          child: Icon(
            widget.icon,
            color: Colors.white,
            size: widget.size * 0.46,
          ),
        ),
      ),
    );
  }
}

/// Gradient-filled button with ripple.
class _GradientButton extends StatelessWidget {
  final String text;
  final Color start;
  final Color end;
  final VoidCallback onTap;

  const _GradientButton({
    required this.text,
    required this.start,
    required this.end,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [start, end],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Center(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: .2,
                fontSize: 15.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
