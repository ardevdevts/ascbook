import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'app_surfaces.dart';

/// A floating glass surface using the app's glass tokens.
///
/// Use [compact] for small chrome (navigation pill, FAB, floating pills) and
/// the default panel style for larger surfaces (menus, dialogs, sheets).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.compact = false,
    this.shape = BoxShape.rectangle,
    this.borderRadius,
    this.padding,
    this.blurEnabled = true,
    this.repaintBoundary = true,
  }) : assert(
         shape == BoxShape.circle || borderRadius != null,
         'Rounded glass surfaces need a borderRadius.',
       );

  final Widget child;
  final bool compact;
  final BoxShape shape;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool blurEnabled;
  final bool repaintBoundary;

  @override
  Widget build(BuildContext context) {
    final surfaces = AppSurfaces.of(context);
    final fill = compact ? surfaces.glassFill : surfaces.glassPanel;
    final border = compact ? surfaces.glassBorder : surfaces.glassPanelBorder;
    final shadow = compact ? surfaces.glassShadow : surfaces.glassPanelShadow;
    final blur = compact ? AppSurfaces.glassBlur : AppSurfaces.glassPanelBlur;
    final radius = shape == BoxShape.circle ? null : borderRadius!;

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        shape: shape,
        borderRadius: radius,
        border: Border.all(color: border, width: 0.6),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    Widget clipped = BackdropFilter(
      enabled: blurEnabled,
      filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      child: content,
    );
    clipped = shape == BoxShape.circle
        ? ClipOval(child: clipped)
        : ClipRRect(
            borderRadius: radius!,
            clipBehavior: Clip.antiAlias,
            child: clipped,
          );

    Widget result = DecoratedBox(
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: radius,
        boxShadow: shadow,
      ),
      child: clipped,
    );

    if (repaintBoundary) {
      result = RepaintBoundary(child: result);
    }
    return result;
  }
}

/// A dialog shell that renders its [child] on a glass panel.
///
/// Use this for custom [Dialog] content. Standard [AlertDialog] and
/// [SimpleDialog] already inherit the glass panel colors from the theme.
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.child,
    this.padding,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 28,
      vertical: 24,
    ),
    this.maxWidth = 480,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsets insetPadding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      insetPadding: insetPadding,
      clipBehavior: Clip.none,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(14),
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// Shows a modal bottom sheet on a glass panel with a drag handle.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  BoxConstraints? constraints,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    constraints: constraints,
    backgroundColor: Colors.transparent,
    elevation: 0,
    showDragHandle: false,
    clipBehavior: Clip.none,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    builder: (sheetContext) => GlassSurface(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _GlassSheetHandle(),
          Flexible(child: builder(sheetContext)),
        ],
      ),
    ),
  );
}

class _GlassSheetHandle extends StatelessWidget {
  const _GlassSheetHandle();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: true,
      label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      onTap: () {
        Navigator.of(context).maybePop();
      },
      child: SizedBox(
        height: 48,
        child: Center(
          child: Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.outline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}
