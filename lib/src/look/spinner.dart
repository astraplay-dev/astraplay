import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// A turning arc that says that something loads. As big as it may be. Not part
/// of the public API.
class Spinner extends StatefulWidget {
  /// [label] is the text for screen readers.
  const Spinner({super.key, required this.label});

  /// The text for screen readers.
  final String label;

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    role: SemanticsRole.loadingSpinner,
    child: RotationTransition(
      turns: _turns,
      child: const CustomPaint(size: Size.infinite, painter: _ArcPainter()),
    ),
  );
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
    Offset.zero & size,
    0,
    math.pi * 1.4,
    false,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3,
  );

  @override
  bool shouldRepaint(_ArcPainter old) => false;
}
