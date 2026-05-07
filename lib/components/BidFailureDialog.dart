import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class BidFailureDialog extends StatelessWidget {
  final String errorMessage;

  const BidFailureDialog({Key? key, this.errorMessage = 'Please try again.'})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    const Color danger = Color(0xFFEF4444); // red-500
    const Color dangerDark = Color(0xFFDC2626); // red-600

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Glassy card
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: Colors.white.withOpacity(0.96),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.10),
                  blurRadius: 22,
                  offset: const Offset(0, 14),
                ),
              ],
              border: Border.all(color: Colors.black.withOpacity(0.05)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Title
                Text(
                  'Bid Placement Failed',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.black.withOpacity(0.9),
                  ),
                ),
                const SizedBox(height: 8),
                // Error
                Text(
                  errorMessage,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.black.withOpacity(0.6),
                  ),
                ),
                const SizedBox(height: 18),
                // Soft divider
                Container(
                  height: 1,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.08),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // CTA
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: _GradientButton(
                    text: 'Dismiss',
                    start: danger,
                    end: dangerDark,
                    onTap: () =>
                        Navigator.of(context, rootNavigator: true).pop(),
                  ),
                ),
              ],
            ),
          ),

          // Close (X)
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

          // Animated danger badge
          Positioned.fill(
            top: -34,
            child: Align(
              alignment: Alignment.topCenter,
              child: _WobbleBadge(
                size: 68,
                colors: const [danger, dangerDark],
                icon: Icons.error_rounded,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wobbling circular badge (red gradient) for error state.
class _WobbleBadge extends StatefulWidget {
  final double size;
  final List<Color> colors;
  final IconData icon;

  const _WobbleBadge({
    required this.size,
    required this.colors,
    required this.icon,
  });

  @override
  State<_WobbleBadge> createState() => _WobbleBadgeState();
}

class _WobbleBadgeState extends State<_WobbleBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  late final Animation<double> _scale = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutBack,
  );

  late final Animation<double> _wobble = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 1),
    TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 8.0, end: -4.0), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -4.0, end: 0.0), weight: 1),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        return Transform.translate(
          offset: Offset(_wobble.value, 0),
          child: ScaleTransition(
            scale: _scale,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: widget.colors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: widget.colors.last.withOpacity(0.35),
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
          ),
        );
      },
    );
  }
}

/// Reusable gradient button with ripple.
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
