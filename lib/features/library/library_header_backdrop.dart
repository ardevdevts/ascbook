import 'package:material_ui/material_ui.dart';

/// Backdrop behind the Library app bar and browse tabs.
///
/// Paints a tonal gradient wash with faint, soft bookish doodles built from
/// layered translucent strokes, with no blur filter or backdrop blur. Colors
/// derive from the active color scheme so the header follows light, dark, and
/// dynamic color. The painted area extends 24px below the tab row so the
/// library content panel's rounded top corners reveal it.
class LibraryHeaderBackdrop extends StatelessWidget {
  const LibraryHeaderBackdrop({super.key});

  static const double _appBarHeight = 64;
  static const double _tabStripHeight = 52;
  static const double _cornerBleed = 24;

  /// Height the backdrop needs to cover the status bar inset, app bar, tab
  /// strip, and the corner bleed behind the library content panel.
  static double heightFor(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      _appBarHeight +
      _tabStripHeight +
      _cornerBleed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _HeaderWashPainter(scheme: scheme, isDark: isDark),
              ),
              CustomPaint(
                painter: _HeaderDoodlesPainter(
                  scheme: scheme,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderWashPainter extends CustomPainter {
  const _HeaderWashPainter({required this.scheme, required this.isDark});

  final ColorScheme scheme;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final tint = isDark ? 0.24 : 0.16;
    final base = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(
            scheme.primary.withValues(alpha: tint),
            scheme.surfaceContainerHigh,
          ),
          Color.alphaBlend(
            scheme.tertiary.withValues(alpha: tint * 0.55),
            scheme.surfaceContainerHigh,
          ),
          scheme.surfaceContainerHigh,
        ],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, base);

    _glow(
      canvas,
      Offset(size.width * 0.14, size.height * 0.05),
      size.height * 0.95,
      scheme.primary,
      isDark ? 0.26 : 0.16,
    );
    _glow(
      canvas,
      Offset(size.width * 0.88, size.height * 0.18),
      size.height * 0.85,
      scheme.tertiary,
      isDark ? 0.20 : 0.13,
    );
    _glow(
      canvas,
      Offset(size.width * 0.62, size.height * 1.05),
      size.height * 0.8,
      scheme.secondary,
      isDark ? 0.18 : 0.10,
    );
  }

  void _glow(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double alpha,
  ) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_HeaderWashPainter oldDelegate) =>
      oldDelegate.scheme != scheme || oldDelegate.isDark != isDark;
}

typedef _MotifPainter = void Function(Canvas canvas, Paint stroke, Paint fill);

class _HeaderDoodlesPainter extends CustomPainter {
  const _HeaderDoodlesPainter({required this.scheme, required this.isDark});

  final ColorScheme scheme;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height - LibraryHeaderBackdrop._cornerBleed;
    final ink = scheme.primary;
    final accent = scheme.tertiary;
    final compact = w < 600;
    final density = compact ? 0.88 : 1.0;
    final inkAlpha = (isDark ? 0.30 : 0.24) * density;
    final accentAlpha = (isDark ? 0.34 : 0.28) * density;

    _drawMotif(
      canvas,
      center: Offset(w * 0.82, h * 0.82),
      scale: 1.3,
      angle: -0.12,
      color: ink,
      alpha: inkAlpha,
      draw: _drawOpenBook,
    );
    if (!compact) {
      _drawMotif(
        canvas,
        center: Offset(w * 0.30, h * 0.86),
        scale: 0.85,
        angle: -0.05,
        color: ink,
        alpha: inkAlpha * 0.8,
        draw: _drawBookStack,
      );
    }
    _drawMotif(
      canvas,
      center: Offset(w * 0.47, h * 0.28),
      scale: 0.85,
      angle: -0.1,
      color: ink,
      alpha: inkAlpha * 0.85,
      draw: _drawQuill,
    );
    _drawMotif(
      canvas,
      center: Offset(w * 0.64, h * 0.32),
      scale: 0.62,
      angle: 0.18,
      color: accent,
      alpha: accentAlpha,
      draw: _drawBookmark,
    );

    _drawSparkle(
      canvas,
      Offset(w * 0.36, h * 0.30),
      8,
      accent,
      accentAlpha,
    );
    _drawSparkle(
      canvas,
      Offset(w * 0.52, h * 0.62),
      6,
      ink,
      inkAlpha * 0.9,
    );
    _drawSparkle(
      canvas,
      Offset(w * 0.71, h * 0.24),
      7,
      accent,
      accentAlpha,
    );
    _drawSparkle(
      canvas,
      Offset(w * 0.96, h * 0.68),
      9,
      accent,
      accentAlpha * 0.9,
    );
    _drawSparkle(
      canvas,
      Offset(w * 0.42, h * 0.88),
      5,
      ink,
      inkAlpha * 0.8,
    );
    _drawSparkle(
      canvas,
      Offset(w * 0.88, h * 0.20),
      5,
      ink,
      inkAlpha * 0.8,
    );
  }

  void _drawMotif(
    Canvas canvas, {
    required Offset center,
    required double scale,
    required double angle,
    required Color color,
    required double alpha,
    required _MotifPainter draw,
  }) {
    Paint outline(double width, double opacity) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: alpha * opacity);
    final halo = outline(10, 0.08);
    final soft = outline(7, 0.12);
    final mid = outline(4.5, 0.18);
    final stroke = outline(2.4, 1);
    final fill = Paint()
      ..style = PaintingStyle.fill
      ..color = color.withValues(alpha: alpha * 0.35);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(scale);
    draw(canvas, halo, halo);
    draw(canvas, soft, soft);
    draw(canvas, mid, mid);
    draw(canvas, stroke, fill);
    canvas.restore();
  }

  void _drawSparkle(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double alpha,
  ) {
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha * 0.35),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 2.6));
    canvas.drawCircle(center, radius * 2.6, glow);
    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = color.withValues(alpha: alpha);
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
        center.dx + radius * 0.16,
        center.dy - radius * 0.16,
        center.dx + radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + radius * 0.16,
        center.dy + radius * 0.16,
        center.dx,
        center.dy + radius,
      )
      ..quadraticBezierTo(
        center.dx - radius * 0.16,
        center.dy + radius * 0.16,
        center.dx - radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - radius * 0.16,
        center.dy - radius * 0.16,
        center.dx,
        center.dy - radius,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_HeaderDoodlesPainter oldDelegate) =>
      oldDelegate.scheme != scheme || oldDelegate.isDark != isDark;
}

void _drawOpenBook(Canvas canvas, Paint stroke, Paint fill) {
  final left = Path()
    ..moveTo(0, -8)
    ..cubicTo(-10, -14, -25, -15, -36, -10)
    ..lineTo(-36, 14)
    ..cubicTo(-25, 10, -10, 11, 0, 18)
    ..close();
  final right = Path()
    ..moveTo(0, -8)
    ..cubicTo(10, -14, 25, -15, 36, -10)
    ..lineTo(36, 14)
    ..cubicTo(25, 10, 10, 11, 0, 18)
    ..close();
  canvas.drawPath(left, fill);
  canvas.drawPath(right, fill);
  canvas.drawPath(left, stroke);
  canvas.drawPath(right, stroke);
  canvas.drawLine(const Offset(0, -8), const Offset(0, 18), stroke);
  for (final y in const [-2.0, 4.0, 10.0]) {
    final leftLine = Path()
      ..moveTo(-29, y - 1)
      ..quadraticBezierTo(-19, y - 4, -9, y);
    final rightLine = Path()
      ..moveTo(9, y)
      ..quadraticBezierTo(19, y - 4, 29, y - 1);
    canvas.drawPath(leftLine, stroke);
    canvas.drawPath(rightLine, stroke);
  }
}

void _drawBookmark(Canvas canvas, Paint stroke, Paint fill) {
  final path = Path()
    ..moveTo(-10, -20)
    ..lineTo(10, -20)
    ..lineTo(10, 20)
    ..lineTo(0, 11)
    ..lineTo(-10, 20)
    ..close();
  canvas.drawPath(path, fill);
  canvas.drawPath(path, stroke);
}

void _drawBookStack(Canvas canvas, Paint stroke, Paint fill) {
  RRect book(double left, double top, double width, double height) =>
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, width, height),
        const Radius.circular(4),
      );
  final books = [
    book(-38, 10, 76, 16),
    book(-33, -6, 64, 14),
    book(-25, -21, 50, 13),
  ];
  for (final b in books) {
    canvas.drawRRect(b, fill);
    canvas.drawRRect(b, stroke);
  }
  canvas.drawLine(const Offset(-28, 10), const Offset(-28, 26), stroke);
  canvas.drawLine(const Offset(-24, -6), const Offset(-24, 8), stroke);
  canvas.drawLine(const Offset(-17, -21), const Offset(-17, -8), stroke);
  canvas.drawLine(const Offset(22, 16), const Offset(34, 16), stroke);
  canvas.drawLine(const Offset(22, 20), const Offset(32, 20), stroke);
}

void _drawQuill(Canvas canvas, Paint stroke, Paint fill) {
  final feather = Path()
    ..moveTo(-24, 24)
    ..cubicTo(-26, 8, -12, -14, 20, -24)
    ..cubicTo(22, -6, 14, 12, -4, 20)
    ..cubicTo(-10, 23, -18, 25, -24, 24)
    ..close();
  canvas.drawPath(feather, fill);
  canvas.drawPath(feather, stroke);
  final stem = Path()
    ..moveTo(-28, 28)
    ..quadraticBezierTo(-4, 6, 16, -20);
  canvas.drawPath(stem, stroke);
  canvas.drawLine(const Offset(-2, 8), const Offset(-8, 0), stroke);
  canvas.drawLine(const Offset(4, 0), const Offset(-1, -9), stroke);
  canvas.drawLine(const Offset(9, -8), const Offset(6, -16), stroke);
}
