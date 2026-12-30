import 'package:material_ui/material_ui.dart';

/// Backdrop behind the Library app bar and browse tabs.
///
/// Paints a tonal gradient wash, with no blur filter or backdrop blur.
/// Colors derive from the active color scheme so the header follows light,
/// dark, and dynamic color. The painted area extends 24px below the tab row
/// so the library content panel's rounded top corners reveal it.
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
          child: CustomPaint(
            painter: _HeaderWashPainter(scheme: scheme, isDark: isDark),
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
