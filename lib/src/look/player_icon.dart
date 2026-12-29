import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// What a [PlayerIcon] shows. Not part of the public API.
enum PlayerIconShape {
  /// A triangle.
  play,

  /// Two bars.
  pause,

  /// Two triangles to the left.
  rewind,

  /// Two triangles to the right.
  forward,

  /// A 10 in an arrow that turns back.
  back10,

  /// A 10 in an arrow that turns forward.
  forward10,

  /// A triangle against a bar.
  next,

  /// A gear.
  settings,

  /// An i in a circle.
  info,

  /// An arrow head, which mirrors in right-to-left locales.
  chevron,

  /// A tick.
  check,

  /// A cross.
  close,
}

/// An icon that is drawn, so that it needs no icon font in the app. Its size
/// and colour come from the [IconTheme] unless they are given. Not part of the
/// public API.
class PlayerIcon extends StatelessWidget {
  /// Draws [shape].
  const PlayerIcon(
    this.shape, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  /// What to draw.
  final PlayerIconShape shape;

  /// The width and height.
  final double? size;

  /// The colour.
  final Color? color;

  /// The text for screen readers.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    return Semantics(
      label: semanticLabel,
      child: CustomPaint(
        size: Size.square(size ?? theme.size ?? 24),
        painter: _IconPainter(
          shape,
          color ?? theme.color ?? const Color(0xFFFFFFFF),
          mirrored:
              shape == PlayerIconShape.chevron &&
              Directionality.of(context) == TextDirection.rtl,
        ),
      ),
    );
  }
}

/// Paints on a grid of 24 by 24.
class _IconPainter extends CustomPainter {
  const _IconPainter(this.shape, this.color, {required this.mirrored});

  final PlayerIconShape shape;
  final Color color;
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    if (mirrored) _mirror(canvas);
    final Paint fill = Paint()..color = color;
    final Paint line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    switch (shape) {
      case PlayerIconShape.play:
        canvas.drawPath(_triangle(8, 19, 7), fill);
      case PlayerIconShape.pause:
        canvas
          ..drawRect(const Rect.fromLTRB(6, 5, 10, 19), fill)
          ..drawRect(const Rect.fromLTRB(14, 5, 18, 19), fill);
      case PlayerIconShape.rewind:
        _mirror(canvas);
        _twoTriangles(canvas, fill);
      case PlayerIconShape.forward:
        _twoTriangles(canvas, fill);
      case PlayerIconShape.back10:
        canvas.save();
        _mirror(canvas);
        _turn(canvas, line, fill);
        canvas.restore();
        _ten(canvas, line);
      case PlayerIconShape.forward10:
        _turn(canvas, line, fill);
        _ten(canvas, line);
      case PlayerIconShape.next:
        canvas
          ..drawPath(_triangle(6, 14.5, 6), fill)
          ..drawRect(const Rect.fromLTRB(16, 6, 18, 18), fill);
      case PlayerIconShape.settings:
        canvas.drawPath(_gear(), fill);
      case PlayerIconShape.info:
        canvas
          ..drawCircle(const Offset(12, 12), 9, line)
          ..drawRect(const Rect.fromLTRB(11, 7, 13, 9), fill)
          ..drawRect(const Rect.fromLTRB(11, 11, 13, 17), fill);
      case PlayerIconShape.chevron:
        canvas.drawPath(_lines(9, 6.5, 14.5, 12, 9, 17.5), line);
      case PlayerIconShape.check:
        canvas.drawPath(_lines(4, 12, 9, 17, 20, 6), line);
      case PlayerIconShape.close:
        canvas
          ..drawLine(const Offset(6, 6), const Offset(18, 18), line)
          ..drawLine(const Offset(18, 6), const Offset(6, 18), line);
    }
  }

  static void _mirror(Canvas canvas) => canvas
    ..translate(24, 0)
    ..scale(-1, 1);

  /// Points to the right, from [left] to [tip], [half] up and down.
  static Path _triangle(double left, double tip, double half) => Path()
    ..moveTo(left, 12 - half)
    ..lineTo(tip, 12)
    ..lineTo(left, 12 + half)
    ..close();

  static void _twoTriangles(Canvas canvas, Paint fill) => canvas
    ..drawPath(_triangle(4, 12.5, 6), fill)
    ..drawPath(_triangle(13, 21.5, 6), fill);

  static Path _lines(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
  ) => Path()
    ..moveTo(ax, ay)
    ..lineTo(bx, by)
    ..lineTo(cx, cy);

  /// Three quarters of a circle, ending in an arrow head at the top that points
  /// to the right.
  static void _turn(Canvas canvas, Paint line, Paint fill) => canvas
    ..drawArc(
      Rect.fromCircle(center: const Offset(12, 13), radius: 7.5),
      0,
      math.pi * 1.5,
      false,
      line,
    )
    ..drawPath(
      Path()
        ..moveTo(12, 1)
        ..lineTo(16.5, 5.5)
        ..lineTo(12, 10)
        ..close(),
      fill,
    );

  static void _ten(Canvas canvas, Paint line) {
    line.strokeWidth = 1.3;
    canvas
      ..drawPath(_lines(8.4, 12, 9.9, 11.2, 9.9, 16.6), line)
      ..drawRRect(
        RRect.fromLTRBR(12, 11.4, 15.2, 16, const Radius.circular(1.5)),
        line,
      );
  }

  /// Eight teeth around a hole.
  static Path _gear() {
    final Path path = Path()..fillType = PathFillType.evenOdd;
    const double step = math.pi / 4;
    for (int i = 0; i < 8; i++) {
      for (final (double turn, double radius) in const <(double, double)>[
        (-0.30, 7.2),
        (-0.19, 9.8),
        (0.19, 9.8),
        (0.30, 7.2),
      ]) {
        final double angle = (i + turn) * step;
        final double x = 12 + radius * math.sin(angle);
        final double y = 12 - radius * math.cos(angle);
        i == 0 && turn == -0.30 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
    }
    return path
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3.4));
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.shape != shape || old.color != color || old.mirrored != mirrored;
}
