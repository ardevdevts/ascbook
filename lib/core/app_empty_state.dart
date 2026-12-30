import 'package:material_new_shapes/material_new_shapes.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon, MaterialShapes;

import 'app_icons.dart';

/// Empty state: an M3 expressive shape filled with the raised surface
/// behind the icon, followed by title, optional description, and action.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
    this.shape,
  });

  final AppIconData icon;
  final String title;
  final String? description;
  final Widget? action;

  /// Backdrop shape; defaults to the M3 arch.
  final RoundedPolygon? shape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 112,
              height: 112,
              decoration: ShapeDecoration(
                color: scheme.surfaceContainerHigh,
                shape: _PolygonShapeBorder(shape ?? MaterialShapes.arch),
              ),
              child: Center(
                child: AppIcon(icon, size: 44, color: scheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLargeEmphasized,
            ),
            if (description != null) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Adapts an M3 [RoundedPolygon] (normalized to the unit square) to a
/// [ShapeBorder] filling the given rect.
class _PolygonShapeBorder extends ShapeBorder {
  const _PolygonShapeBorder(this.polygon);

  final RoundedPolygon polygon;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final matrix = Matrix4.identity()
      ..translateByDouble(rect.left, rect.top, 0, 1)
      ..scaleByDouble(rect.width, rect.height, 1, 1);
    return polygon.toPath().transform(matrix.storage);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder lerpFrom(ShapeBorder? a, double t) => this;

  @override
  ShapeBorder lerpTo(ShapeBorder? b, double t) => this;
}
