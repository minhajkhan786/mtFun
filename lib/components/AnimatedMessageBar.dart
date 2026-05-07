import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Animated, modern toast-style banner that slides from the top,
/// auto-hides, supports swipe-to-dismiss, and shows a timed progress bar.
/// Success = green, Error = red.
class AnimatedMessageBar extends StatefulWidget {
  final String message;
  final bool isError;
  final VoidCallback? onDismissed;

  /// Optional: control how long it stays visible.
  final Duration displayDuration;

  /// Optional: show an action/cancel icon.
  final bool showClose;

  /// Optional: enable swipe to dismiss.
  final bool swipeToDismiss;

  const AnimatedMessageBar({
    Key? key,
    required this.message,
    this.isError = false,
    this.onDismissed,
    this.displayDuration = const Duration(seconds: 3),
    this.showClose = true,
    this.swipeToDismiss = true,
  }) : super(key: key);

  @override
  State<AnimatedMessageBar> createState() => _AnimatedMessageBarState();
}

class _AnimatedMessageBarState extends State<AnimatedMessageBar>
    with SingleTickerProviderStateMixin {
  late Timer _hideTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    // Enter animation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _visible = true);
      _startAutoHideTimer();
    });
  }

  void _startAutoHideTimer() {
    _hideTimer = Timer(widget.displayDuration, _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    setState(() => _visible = false);
    // wait for slide/fade out then notify
    Future.delayed(const Duration(milliseconds: 260), () {
      if (mounted && widget.onDismissed != null) {
        widget.onDismissed!();
      }
    });
  }

  @override
  void dispose() {
    if (_hideTimer.isActive) _hideTimer.cancel();
    super.dispose();
  }

  // Success: green gradient | Error: red gradient
  (Color, Color) _colors() {
    if (widget.isError) {
      // deep red -> lighter red
      return (const Color(0xFFD32F2F), const Color(0xFFEF5350));
    }
    // deep green -> lighter green
    return (const Color(0xFF2E7D32), const Color(0xFF66BB6A));
  }

  IconData _icon() =>
      widget.isError ? Icons.error_rounded : Icons.check_circle_rounded;

  @override
  Widget build(BuildContext context) {
    final (start, end) = _colors();

    // For swipe-to-dismiss UX, wrap with Dismissible (optional).
    final bar = _MessageSurface(
      start: start,
      end: end,
      icon: _icon(),
      message: widget.message,
      showClose: widget.showClose,
      onClose: _dismiss,
      duration: widget.displayDuration,
    );

    Widget content = bar;
    if (widget.swipeToDismiss) {
      content = Dismissible(
        key: const ValueKey('animated_message_bar'),
        direction: DismissDirection.up,
        onDismissed: (_) => _dismiss(),
        child: bar,
      );
    }

    return SafeArea(
      bottom: false,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        offset: _visible ? Offset.zero : const Offset(0, -1),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 240),
          opacity: _visible ? 1 : 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: content,
          ),
        ),
      ),
    );
  }
}

class _MessageSurface extends StatelessWidget {
  final Color start;
  final Color end;
  final IconData icon;
  final String message;
  final bool showClose;
  final VoidCallback onClose;
  final Duration duration;

  const _MessageSurface({
    Key? key,
    required this.start,
    required this.end,
    required this.icon,
    required this.message,
    required this.showClose,
    required this.onClose,
    required this.duration,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Card-like surface with gradient, soft shadow, and progress bar
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [start, end],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            // subtle elevation
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Content row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (showClose) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: onClose,
                      customBorder: const CircleBorder(),
                      child: const Padding(
                        padding: EdgeInsets.all(6.0),
                        child: Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Top progress bar that depletes over [duration]
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _TimedProgress(duration: duration),
            ),

            // Accent left stripe
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(14),
                      bottomLeft: Radius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimedProgress extends StatelessWidget {
  final Duration duration;
  const _TimedProgress({Key? key, required this.duration}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Fills from full -> empty to indicate remaining time
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(14),
        topRight: Radius.circular(14),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1.0, end: 0.0),
        duration: duration,
        curve: Curves.linear,
        builder: (context, value, _) {
          return LinearProgressIndicator(
            value: value,
            backgroundColor: Colors.white.withOpacity(0.10),
            valueColor: AlwaysStoppedAnimation<Color>(
              Colors.white.withOpacity(0.85),
            ),
            minHeight: 3,
          );
        },
      ),
    );
  }
}
