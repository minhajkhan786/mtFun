// import 'dart:math' as math;
//
// import 'package:flutter/material.dart';
//
// class SpiralLoader extends StatefulWidget {
//   const SpiralLoader({super.key, this.size = 66, this.strokeWidth = 6.0});
//
//   final double size;
//   final double strokeWidth;
//
//   @override
//   State<SpiralLoader> createState() => _SpiralLoaderState();
// }
//
// class _SpiralLoaderState extends State<SpiralLoader>
//     with TickerProviderStateMixin {
//   late final AnimationController _rotCtrl; // continuous rotation
//   late final AnimationController _tailCtrl; // tail grow/shrink
//   late final Animation<double> _rotation; // 0..1
//   late final Animation<double> _tail; // 0..1 eased
//
//   @override
//   void initState() {
//     super.initState();
//
//     // Smooth infinite rotation
//     _rotCtrl = AnimationController(
//       vsync: this,
//       duration: const Duration(milliseconds: 1400),
//     )..repeat();
//
//     _rotation = CurvedAnimation(parent: _rotCtrl, curve: Curves.linear);
//
//     // Tail animation: expands & contracts
//     _tailCtrl = AnimationController(
//       vsync: this,
//       duration: const Duration(milliseconds: 1100),
//     )..repeat(reverse: true);
//
//     _tail = CurvedAnimation(
//       parent: _tailCtrl,
//       curve: Curves.easeInOutCubic, // buttery motion like in video
//     );
//   }
//
//   @override
//   void dispose() {
//     _rotCtrl.dispose();
//     _tailCtrl.dispose();
//     super.dispose();
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return AnimatedBuilder(
//       animation: Listenable.merge([_rotation, _tail]),
//       builder: (context, _) {
//         return Transform.rotate(
//           angle: _rotation.value * 2 * math.pi,
//           child: CustomPaint(
//             size: Size.square(widget.size),
//             painter: _SpiralPainter(
//               strokeWidth: widget.strokeWidth,
//               tail: _tail.value,
//               // shader sweep also gently drifts using rotation (gives “flow”)
//               shaderPhase: _rotation.value,
//             ),
//           ),
//         );
//       },
//     );
//   }
// }
//
// class _SpiralPainter extends CustomPainter {
//   _SpiralPainter({
//     required this.strokeWidth,
//     required this.tail,
//     required this.shaderPhase,
//   });
//
//   final double strokeWidth;
//   final double tail; // 0..1 (controls arc length)
//   final double shaderPhase; // 0..1 (moves gradient)
//
//   // brand colors
//   static const Color _pink = Color(0xFFFF77B1);
//   static const Color _pink2 = Color(0xFFFF8BC0);
//   static const Color _purple = Color(0xFF6A2FB9);
//
//   @override
//   void paint(Canvas canvas, Size size) {
//     final center = size.center(Offset.zero);
//     final r = (size.shortestSide - strokeWidth) / 2;
//
//     // subtle track circle
//     final track = Paint()
//       ..color = _purple.withOpacity(0.06)
//       ..style = PaintingStyle.stroke
//       ..strokeWidth = strokeWidth;
//     canvas.drawCircle(center, r, track);
//
//     // Tail length maps from ~70° → ~320°
//     final double minSweep = math.pi * 0.39; // ~70°
//     final double maxSweep = math.pi * 1.78; // ~320°
//     final double sweep = lerpDouble(minSweep, maxSweep, tail)!;
//
//     // Start always at 12 o'clock; we leave a gap naturally due to sweep < 360
//     const double start = -math.pi / 2;
//
//     final rect = Rect.fromCircle(center: center, radius: r);
//
//     // Moving gradient around the ring (shaderPhase rotates it)
//     final gradient = SweepGradient(
//       startAngle: start + shaderPhase * 2 * math.pi,
//       endAngle: start + shaderPhase * 2 * math.pi + 2 * math.pi,
//       colors: const [
//         _pink,
//         _pink2,
//         _purple,
//         _pink, // loop back
//       ],
//       stops: const [0.0, 0.55, 0.86, 1.0],
//       tileMode: TileMode.repeated,
//     );
//
//     final arcPaint = Paint()
//       ..style = PaintingStyle.stroke
//       ..strokeCap = StrokeCap.round
//       ..strokeWidth = strokeWidth
//       ..shader = gradient.createShader(rect);
//
//     // Main animated arc (rounded ends = swirl look)
//     canvas.drawArc(rect, start, sweep, false, arcPaint);
//
//     // Head dot (small glowing tip like in many swirl loaders)
//     final double headAngle = start + sweep;
//     final Offset head = Offset(
//       center.dx + r * math.cos(headAngle),
//       center.dy + r * math.sin(headAngle),
//     );
//
//     // glow
//     final glow = Paint()
//       ..color = _pink.withOpacity(0.35)
//       ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
//     canvas.drawCircle(head, strokeWidth * 0.9, glow);
//
//     // solid head
//     final headPaint = Paint()..color = _pink2;
//     canvas.drawCircle(head, strokeWidth * 0.55, headPaint);
//
//     // Small detached purple arc near the gap (signature touch)
//     final smallSweep = math.pi / 7.5; // ~24°
//     final double gapCenter = start - math.pi / 18; // a bit counter‑clockwise
//     final smallStart = gapCenter - smallSweep / 2;
//     final smallPaint = Paint()
//       ..style = PaintingStyle.stroke
//       ..strokeCap = StrokeCap.round
//       ..strokeWidth = strokeWidth
//       ..color = _purple.withOpacity(0.95);
//     canvas.drawArc(rect, smallStart, smallSweep, false, smallPaint);
//   }
//
//   @override
//   bool shouldRepaint(covariant _SpiralPainter oldDelegate) {
//     return oldDelegate.tail != tail ||
//         oldDelegate.shaderPhase != shaderPhase ||
//         oldDelegate.strokeWidth != strokeWidth;
//   }
//
//   // simple lerp helper (null-safety)
//   double? lerpDouble(num a, num b, double t) => a + (b - a) * t;
// }
